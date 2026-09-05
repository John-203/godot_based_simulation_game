"""Normalize one aligned pupil/frame/sclera set into canonical tint masks.

The three sources must share one canvas and registration. A single union crop
is applied to every layer so their relative placement survives tight storage.
The default layout keeps one screen-left eye; the other eye is mirrored by the
workbench. Very-low-alpha generation noise is removed before calculation.
"""

from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image


EDGE_PADDING = 3
ALPHA_NOISE_THRESHOLD = 8


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("--pupil-source", type=Path, required=True)
    parser.add_argument("--frame-source", type=Path, required=True)
    parser.add_argument("--sclera-source", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--style-id", default="anime_basic_01")
    parser.add_argument(
        "--layout",
        choices=("mirror_x", "paired"),
        default="mirror_x",
        help="mirror_x stores one eye; paired retains the complete source pair",
    )
    parser.add_argument(
        "--source-side",
        choices=("screen_left", "screen_right"),
        default="screen_left",
        help="single-eye side retained when --layout=mirror_x",
    )
    return parser.parse_args()


def load_rgba(path: Path) -> Image.Image:
    image = Image.open(path).convert("RGBA")
    if image.getbbox() is None:
        raise ValueError(f"source has no visible pixels: {path}")
    return image


def cleaned_alpha(image: Image.Image) -> np.ndarray:
    alpha = np.asarray(image, dtype=np.uint8)[:, :, 3].copy()
    alpha[alpha <= ALPHA_NOISE_THRESHOLD] = 0
    return alpha


def union_crop(
    alphas: dict[str, np.ndarray], side: str | None = None
) -> tuple[int, int, int, int]:
    visible = np.zeros_like(next(iter(alphas.values())), dtype=bool)
    for alpha in alphas.values():
        visible |= alpha > 0
    if side is not None:
        midpoint = visible.shape[1] // 2
        if side == "screen_left":
            visible[:, midpoint:] = False
        else:
            visible[:, :midpoint] = False
    ys, xs = np.nonzero(visible)
    if len(xs) == 0:
        raise ValueError("layer set has no visible pixels after alpha cleanup")
    height, width = visible.shape
    return (
        max(0, int(xs.min()) - EDGE_PADDING),
        max(0, int(ys.min()) - EDGE_PADDING),
        min(width, int(xs.max()) + 1 + EDGE_PADDING),
        min(height, int(ys.max()) + 1 + EDGE_PADDING),
    )


def alpha_bbox(alpha: np.ndarray, side: str) -> tuple[int, int, int, int]:
    visible = alpha > 0
    midpoint = visible.shape[1] // 2
    if side == "screen_left":
        visible[:, midpoint:] = False
    else:
        visible[:, :midpoint] = False
    ys, xs = np.nonzero(visible)
    if len(xs) == 0:
        raise ValueError(f"{side} sclera has no visible pixels")
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def canonical_mask(image: Image.Image, alpha: np.ndarray, crop: tuple[int, int, int, int]) -> Image.Image:
    rgba = np.zeros((image.height, image.width, 4), dtype=np.uint8)
    rgba[:, :, 3] = alpha
    visible = alpha > 0
    rgba[:, :, :3][visible] = 255
    return Image.fromarray(rgba, "RGBA").crop(crop)


def main() -> None:
    args = parse_args()
    sources = {
        "pupil": args.pupil_source,
        "frame": args.frame_source,
        "sclera": args.sclera_source,
    }
    images = {name: load_rgba(path) for name, path in sources.items()}
    sizes = {image.size for image in images.values()}
    if len(sizes) != 1:
        raise ValueError(f"eye layers must share one canvas size, got: {sorted(sizes)}")

    alphas = {name: cleaned_alpha(image) for name, image in images.items()}
    crop_side = args.source_side if args.layout == "mirror_x" else None
    crop = union_crop(alphas, crop_side)
    filenames = {
        "pupil": f"eyes_pupil_01_{args.style_id}.png",
        "frame": f"eyes_frame_01_{args.style_id}.png",
        "sclera": f"eyes_sclera_01_{args.style_id}.png",
    }
    for name, image in images.items():
        destination = args.output_dir / name / filenames[name]
        destination.parent.mkdir(parents=True, exist_ok=True)
        canonical_mask(image, alphas[name], crop).save(destination)
        print(f"{name}: {destination}")
    print(f"source_canvas: {next(iter(sizes))}")
    print(f"shared_crop: {crop}")
    print(f"canonical_size: {(crop[2] - crop[0], crop[3] - crop[1])}")
    print(f"layout: {args.layout}")
    if args.layout == "mirror_x":
        sclera_box = alpha_bbox(alphas["sclera"], args.source_side)
        eye_anchor_global = (
            (sclera_box[0] + sclera_box[2]) / 2.0,
            (sclera_box[1] + sclera_box[3]) / 2.0,
        )
        source_width = next(iter(sizes))[0]
        pair_center_x = source_width / 2.0
        pair_anchor = (
            eye_anchor_global[0] - crop[0],
            eye_anchor_global[1] - crop[1],
        )
        source_pair_spacing = 2.0 * abs(pair_center_x - eye_anchor_global[0])
        print(f"source_side: {args.source_side}")
        print(f"pair_anchor: {pair_anchor}")
        print(f"source_pair_spacing: {source_pair_spacing}")


if __name__ == "__main__":
    main()
