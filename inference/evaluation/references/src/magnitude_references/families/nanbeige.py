"""Independent float32 reference for `nanbeige` GGUFs (Nanbeige4.3-3B): the plain GQA Llama block run in
`nanbeige.num_loops` passes over one set of weights.

Model definition: the checkpoint's own `modeling_nanbeige.py` (`NanbeigeModel.forward`): every pass runs
all layers, then the final norm, unless `skip_loop_final_norm` leaves that norm to after the last pass;
the next pass starts from the normalized stream. Each pass has its own attention history, which a full
forward over the sequence gives for free, since a pass reads only the keys and values its own layers
projected from its own input.
"""
from __future__ import annotations

import torch

from magnitude_references.families.llama import LlamaReference
from magnitude_references.gguf import Package
from magnitude_references.model import Rotary, Weights, default_inv_freq, rms_norm, visibility


class NanbeigeReference(LlamaReference):
    architecture = "nanbeige"

    def __init__(self, package: Package, weights: Weights, layers: int | None = None):
        super().__init__(package, weights, layers)
        self.loops = package.key("num_loops")
        self.skip_loop_final_norm = bool(package.key("skip_loop_final_norm", False))

    def hidden(self, tokens: torch.Tensor, taps: tuple[int, ...] = ()) -> tuple[torch.Tensor, list[torch.Tensor]]:
        if taps:
            raise ValueError("a looped decoder has no single stream to tap")
        w = self.weights
        positions = torch.arange(tokens.shape[1], device=tokens.device)
        rotary = Rotary.build(positions, default_inv_freq(self.rope_base, self.head_dim))
        visible = visibility(positions, positions)
        x = w("token_embd.weight")[tokens]
        norm = w("output_norm.weight")
        for loop in range(self.loops):
            for layer in range(self.block_count):
                x = self.block(x, layer, rotary, visible)
            if not self.skip_loop_final_norm and loop + 1 < self.loops:
                x = rms_norm(x, norm, self.eps)
        return rms_norm(x, norm, self.eps), []

    def hf_config(self) -> dict:
        raise NotImplementedError("transformers has no `nanbeige` model: the checkpoint ships its own modeling code")

    def hf_parameters(self) -> dict[str, torch.Tensor]:
        raise NotImplementedError("transformers has no `nanbeige` model: the checkpoint ships its own modeling code")
