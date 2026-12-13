//! Nanbeige's looped `llama` feature set, from a header shaped as Nanbeige4.3-3B's
//! (22 blocks, run twice, each pass ending in the exit norm).

use magnitude_artifacts::{
    gguf::{ByteOrder, Directory, Metadata as Entry, Scalar, Value},
    ArtifactIdentity, PackageIdentity, UnsupportedReason,
};
use magnitude_family_common::headers::{add_tensor, set};
use magnitude_family_contracts::{
    BlockTransition, ExitNorm, FamilyError, ModelDefinition, ModelFamily, Operator,
};
use magnitude_family_nanbeige::{NanbeigeFamily, ARCHITECTURE};

const BLOCKS: u64 = 22;
const HIDDEN: u64 = 3072;
const HEADS: u64 = 48;
const KV_HEADS: u64 = 8;
const WIDTH: u64 = 128;
const FFN: u64 = 10752;
const VOCABULARY: u64 = 166144;

fn identity() -> PackageIdentity {
    PackageIdentity {
        target: ArtifactIdentity([9; 32]),
        projector: None,
    }
}

fn unsigned(value: u64) -> Value {
    Value::Scalar(Scalar::Unsigned(value))
}

fn float(value: f64) -> Value {
    Value::Scalar(Scalar::Float(value))
}

fn nanbeige() -> Directory {
    let mut directory = Directory {
        version: 3,
        byte_order: ByteOrder::Little,
        alignment: 32,
        data_offset: 0,
        metadata: Vec::<Entry>::new(),
        tensors: Vec::new(),
    };
    let text = |value: &str| Value::Scalar(Scalar::String(value.into()));
    set(&mut directory, "general.architecture", text(ARCHITECTURE));
    for (key, value) in [
        ("block_count", unsigned(BLOCKS)),
        ("context_length", unsigned(524_288)),
        ("embedding_length", unsigned(HIDDEN)),
        ("feed_forward_length", unsigned(FFN)),
        ("attention.head_count", unsigned(HEADS)),
        ("attention.head_count_kv", unsigned(KV_HEADS)),
        ("rope.freq_base", float(120_000_000.0)),
        ("attention.layer_norm_rms_epsilon", float(1e-5)),
        ("attention.key_length", unsigned(WIDTH)),
        ("attention.value_length", unsigned(WIDTH)),
        ("vocab_size", unsigned(VOCABULARY)),
        ("rope.dimension_count", unsigned(WIDTH)),
        ("num_loops", unsigned(2)),
        ("skip_loop_final_norm", Value::Scalar(Scalar::Bool(false))),
    ] {
        set(&mut directory, &format!("{ARCHITECTURE}.{key}"), value);
    }
    add_tensor(&mut directory, "token_embd.weight", &[VOCABULARY, HIDDEN]);
    add_tensor(&mut directory, "output.weight", &[VOCABULARY, HIDDEN]);
    add_tensor(&mut directory, "output_norm.weight", &[HIDDEN]);
    let query_rows = HEADS * WIDTH;
    let key_rows = KV_HEADS * WIDTH;
    for block in 0..BLOCKS {
        let mut add = |role: &str, shape: &[u64]| {
            add_tensor(&mut directory, &format!("blk.{block}.{role}"), shape)
        };
        add("attn_norm.weight", &[HIDDEN]);
        add("attn_q.weight", &[query_rows, HIDDEN]);
        add("attn_k.weight", &[key_rows, HIDDEN]);
        add("attn_v.weight", &[key_rows, HIDDEN]);
        add("attn_output.weight", &[HIDDEN, query_rows]);
        add("ffn_norm.weight", &[HIDDEN]);
        add("ffn_gate.weight", &[FFN, HIDDEN]);
        add("ffn_up.weight", &[FFN, HIDDEN]);
        add("ffn_down.weight", &[HIDDEN, FFN]);
    }
    directory
}

fn inspect(directory: &Directory) -> Result<ModelDefinition, FamilyError> {
    NanbeigeFamily.inspect(directory, None, identity())
}

fn key(name: &str) -> String {
    format!("{ARCHITECTURE}.{name}")
}

fn attention_weights(definition: &ModelDefinition, block: usize) -> Vec<String> {
    let Operator::Attention(attention) = &definition.decoder.blocks[block].sublayers[0].op else {
        panic!("a Nanbeige block opens with attention");
    };
    let magnitude_family_contracts::QueryProjection::Full(query) = &attention.query else {
        panic!("full query projection");
    };
    vec![query.name.clone()]
}

fn transitions(definition: &ModelDefinition) -> Vec<(usize, BlockTransition)> {
    definition
        .decoder
        .blocks
        .iter()
        .enumerate()
        .filter_map(|(index, block)| block.transition.map(|transition| (index, transition)))
        .collect()
}

#[test]
fn the_family_claims_only_its_architecture() {
    assert_eq!(NanbeigeFamily.architectures(), &["nanbeige"]);
}

#[test]
fn two_passes_share_weights_and_the_second_starts_from_the_exit_norm() {
    let definition = inspect(&nanbeige()).unwrap();
    assert_eq!(definition.family.0, "nanbeige");
    let decoder = &definition.decoder;
    assert_eq!(
        (decoder.hidden, decoder.vocabulary, decoder.context_limit),
        (HIDDEN, VOCABULARY, 524_288)
    );
    assert_eq!(decoder.blocks.len(), 2 * BLOCKS as usize);
    assert_eq!(
        transitions(&definition),
        vec![(BLOCKS as usize, BlockTransition::ExitNormResidual)]
    );
    for block in 0..BLOCKS as usize {
        assert_eq!(
            attention_weights(&definition, block),
            attention_weights(&definition, block + BLOCKS as usize),
            "pass two reads pass one's weights"
        );
        assert_eq!(
            decoder.blocks[block].sublayers, decoder.blocks[block + BLOCKS as usize].sublayers,
            "a pass is a copy of the physical blocks"
        );
    }
    assert!(matches!(&decoder.exit.norm, ExitNorm::Rms(norm) if norm.weight.name == "output_norm.weight"));
}

#[test]
fn skipping_the_loop_norm_leaves_it_to_the_last_pass() {
    let mut directory = nanbeige();
    set(
        &mut directory,
        &key("skip_loop_final_norm"),
        Value::Scalar(Scalar::Bool(true)),
    );
    let definition = inspect(&directory).unwrap();
    assert_eq!(definition.decoder.blocks.len(), 2 * BLOCKS as usize);
    assert!(transitions(&definition).is_empty());
}

#[test]
fn one_pass_is_the_physical_blocks_alone() {
    let mut directory = nanbeige();
    set(&mut directory, &key("num_loops"), unsigned(1));
    let definition = inspect(&directory).unwrap();
    assert_eq!(definition.decoder.blocks.len(), BLOCKS as usize);
    assert!(transitions(&definition).is_empty());
}

#[test]
fn a_missing_pass_count_names_the_key() {
    let mut directory = nanbeige();
    directory.metadata.retain(|entry| entry.name != key("num_loops"));
    let error = inspect(&directory).unwrap_err();
    assert!(error.reasons.contains(&UnsupportedReason::MissingMetadata {
        key: key("num_loops")
    }));
}

#[test]
fn a_pass_count_outside_the_logical_block_limit_is_refused() {
    for passes in [0, 1 << 40] {
        let mut directory = nanbeige();
        set(&mut directory, &key("num_loops"), unsigned(passes));
        assert!(inspect(&directory).is_err(), "num_loops {passes}");
    }
}

#[test]
fn another_architecture_is_refused() {
    let mut directory = nanbeige();
    set(
        &mut directory,
        "general.architecture",
        Value::Scalar(Scalar::String("llama".into())),
    );
    assert!(inspect(&directory).is_err());
}
