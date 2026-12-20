"""Rebuild the bundled Core ML model from the pinned upstream .pth (URL in the license).

Python 3.11, torch==2.8.0, coremltools==9.0, numpy==1.26.4
Usage: python Tools/convert_super_resolution.py /path/to/realesr-general-x4v3.pth /tmp/SuperResolution.mlpackage
The Mac app only uses the converted model. No Python or network needed at runtime.
"""
import argparse
import hashlib
from pathlib import Path

import coremltools as ct
import torch
from torch import nn


class GeneralX4(nn.Module):
    """Fixed SRVGGNetCompact. See Resources/SuperResolution-LICENSE.txt."""

    def __init__(self):
        super().__init__()
        layers = []
        for i in range(33):
            layers.extend([nn.Conv2d(64 if i else 3, 64, 3, padding=1), nn.PReLU(64)])
        self.body = nn.Sequential(*layers, nn.Conv2d(64, 48, 3, padding=1))

    def forward(self, image):
        residual = nn.functional.pixel_shuffle(self.body(image), 4)
        base = nn.functional.interpolate(image, scale_factor=4, mode="nearest")
        return torch.clamp((base + residual) * 255.0, 0.0, 255.0)


def convert(weights, destination):
    digest = "8dc7edb9ac80ccdc30c3a5dca6616509367f05fbc184ad95b731f05bece96292"
    with weights.open("rb") as stream:
        if hashlib.file_digest(stream, "sha256").hexdigest() != digest:
            raise ValueError("Unexpected Real-ESRGAN checkpoint digest")
        stream.seek(0)
        checkpoint = torch.load(stream, weights_only=True, map_location="cpu")
    network = GeneralX4().eval()
    network.load_state_dict(checkpoint["params"], strict=True)
    shape = (1, 3, 256, 256)
    with torch.inference_mode():
        traced = torch.jit.trace(network, torch.zeros(shape), check_trace=False)
    model = ct.convert(
        traced,
        inputs=[ct.ImageType(name="image", shape=shape, scale=1 / 255, color_layout=ct.colorlayout.RGB)],
        outputs=[ct.ImageType(name="enhanced", color_layout=ct.colorlayout.RGB)],
        minimum_deployment_target=ct.target.macOS14,
        compute_precision=ct.precision.FLOAT16,
        convert_to="mlprogram",
        skip_model_load=True,
    )
    model.short_description = "Real-ESRGAN general x4v3 (256 × 256 RGB)"
    model.license = "BSD-3-Clause, see SuperResolution-LICENSE.txt"
    model.user_defined_metadata["checkpointSHA256"] = digest
    if destination.exists():
        raise FileExistsError(destination)
    model.save(str(destination))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("weights", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    convert(args.weights, args.destination)
