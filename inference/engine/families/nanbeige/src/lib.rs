//! Nanbeige: the `llama` feature set (see `magnitude_family_llama`) run in
//! `nanbeige.num_loops` passes over one set of blocks. Every pass has its own
//! attention history; each pass but the first starts from the residual read
//! back through the exit norm, unless `nanbeige.skip_loop_final_norm` leaves
//! that norm to the last pass.

use magnitude_artifacts::{gguf::Directory, PackageIdentity};
use magnitude_family_common::TextInput;
use magnitude_family_contracts::{
    FamilyError, FamilyInputAdapter, MarkerTokens, ModelDefinition, ModelFamily,
};
use magnitude_family_llama::{inspect_dialect, Dialect};

/// The GGUF architecture Nanbeige's looped models declare.
pub const ARCHITECTURE: &str = "nanbeige";

/// Nanbeige as a [`Dialect`] of the `llama` feature set.
pub const DIALECT: Dialect = Dialect {
    architecture: ARCHITECTURE,
    looped: true,
};

pub struct NanbeigeFamily;

impl ModelFamily for NanbeigeFamily {
    fn name(&self) -> &'static str {
        ARCHITECTURE
    }

    fn architectures(&self) -> &'static [&'static str] {
        &[ARCHITECTURE]
    }

    fn inspect(
        &self,
        target: &Directory,
        projector: Option<&Directory>,
        identity: PackageIdentity,
    ) -> Result<ModelDefinition, FamilyError> {
        inspect_dialect(DIALECT, target, projector, identity).map_err(FamilyError::from)
    }

    /// Text-only input: every token sits at its absolute position.
    fn input_adapter(
        &self,
        definition: &ModelDefinition,
        _markers: &dyn MarkerTokens,
    ) -> Result<FamilyInputAdapter, FamilyError> {
        Ok(Box::new(TextInput::new(definition)))
    }

    fn media_placeholder(&self, _definition: &ModelDefinition) -> Option<&'static str> {
        None
    }
}
