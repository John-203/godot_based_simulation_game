"""Extract canonical front/back hair layers from chroma-key source sheets.

The source silhouettes are not redrawn. Each hairstyle becomes one tightly
cropped, white tintable PNG. Body-family fitting is stored in fit_profiles.json
instead of being baked into duplicated full-canvas textures.
"""

from __future__ import annotations

import argparse
import json
from collections import deque
from dataclasses import dataclass
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw


CANVAS_SIZE = (1024, 1536)
SOURCE_SCALE = 1.30
HAIR_FILL = (255, 255, 255)
FAMILIES = (
    "female_small",
    "female_medium",
    "female_large",
    "male_small",
    "male_medium",
    "male_large",
)


@dataclass(frozen=True)
class HairStyle:
    style_id: str
    display_name: str
    crop: tuple[int, int, int, int]
    scale: float = 1.0
    x_offset: int = 0
    y_offset: int = -8


FRONT_STYLES = (
    HairStyle("spiky_short", "Spiky short", (55, 115, 215, 270), 1.12, 0, -22),
    HairStyle("curtain_long", "Curtain long", (435, 120, 655, 405), 1.00, 0, -7),
    HairStyle("bangs_sidelocks", "Bangs + sidelocks", (55, 410, 225, 680), 1.00, 0, -5),
    HairStyle("bob_bangs", "Bob + bangs", (245, 410, 440, 650), 1.00, 0, -4),
    HairStyle("center_part_long", "Center-part long", (455, 730, 645, 1055), 1.00, 0, -6),
)

BACK_STYLES = (
    HairStyle("straight_long", "Straight long", (255, 115, 420, 370), 1.00, 0, -5),
    HairStyle("short_bob", "Short bob", (665, 115, 850, 305), 1.00, 0, -3),
    HairStyle("tied_long", "Tied long", (465, 405, 630, 720), 1.00, 0, -4),
    HairStyle("wavy_long", "Wavy long", (655, 405, 850, 725), 1.00, 0, -4),
    HairStyle("wavy_volume", "Wavy volume", (25, 725, 235, 1035), 1.00, 0, -4),
    HairStyle("straight_bob", "Straight bob", (245, 725, 445, 950), 1.00, 0, -3),
    HairStyle("curly_volume", "Curly volume", (645, 725, 860, 1045), 1.00, 0, -4),
)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("--front-source", type=Path, required=True)
    parser.add_argument("--back-source", type=Path, required=True)
    parser.add_argument("--body-dir", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--preview-dir", type=Path, required=True)
    return parser.parse_args()


def largest_component(mask: np.ndarray) -> np.ndarray:
    """Return the largest 8-connected component in a binary crop."""
    height, width = mask.shape
    visited = np.zeros_like(mask, dtype=bool)
    best_pixels: list[tuple[int, int]] = []

    for y, x in zip(*np.nonzero(mask)):
        if visited[y, x]:
            continue
        visited[y, x] = True
        queue: deque[tuple[int, int]] = deque([(y, x)])
        pixels: list[tuple[int, int]] = []
        while queue:
            cy, cx = queue.popleft()
            pixels.append((cy, cx))
            for ny in range(max(0, cy - 1), min(height, cy + 2)):
                for nx in range(max(0, cx - 1), min(width, cx + 2)):
                    if mask[ny, nx] and not visited[ny, nx]:
                        visited[ny, nx] = True
                        queue.append((ny, nx))
        if len(pixels) > len(best_pixels):
            best_pixels = pixels

    result = np.zeros_like(mask, dtype=bool)
    if best_pixels:
        ys, xs = zip(*best_pixels)
        result[np.asarray(ys), np.asarray(xs)] = True
    return result


def source_alpha(image: Image.Image) -> np.ndarray:
    """Build a smooth matte from the green-dominance channel."""
    rgb = np.asarray(image.convert("RGB"), dtype=np.int16)
    dominance = rgb[:, :, 1] - np.maximum(rgb[:, :, 0], rgb[:, :, 2])

    # Hair pixels cluster below zero and the supplied green backgrounds above
    # about 80. This fixed transition preserves the original antialiased edge
    # while rejecting the soft green variations and erased-sheet ghosts.
    alpha = np.clip((75.0 - dominance.astype(np.float32)) / 75.0, 0.0, 1.0)
    alpha = alpha * alpha * (3.0 - 2.0 * alpha)
    alpha[alpha < 0.01] = 0.0
    return alpha


def extract_style(image: Image.Image, style: HairStyle) -> Image.Image:
    """Crop one supplied silhouette and return a tightly bounded RGBA mask."""
    x0, y0, x1, y1 = style.crop
    crop = image.crop((x0, y0, x1, y1))
    alpha = source_alpha(crop)
    component = largest_component(alpha >= 0.5)
    if not component.any():
        raise RuntimeError(f"No hair silhouette found for {style.style_id}")

    ys, xs = np.nonzero(component)
    pad = 3
    left = max(0, int(xs.min()) - pad)
    right = min(alpha.shape[1], int(xs.max()) + pad + 1)
    top = max(0, int(ys.min()) - pad)
    bottom = min(alpha.shape[0], int(ys.max()) + pad + 1)
    alpha = alpha[top:bottom, left:right]

    # The supplied artwork is a silhouette library. White RGB follows the body
    # asset contract and lets Godot apply any hair color through self_modulate.
    alpha_bytes = np.round(alpha * 255.0).astype(np.uint8)
    rgba = np.zeros((alpha_bytes.shape[0], alpha_bytes.shape[1], 4), dtype=np.uint8)
    visible = alpha_bytes > 0
    rgba[visible, :3] = HAIR_FILL
    rgba[:, :, 3] = alpha_bytes
    return Image.fromarray(rgba, mode="RGBA")


def body_head_top(body: Image.Image) -> int:
    alpha = np.asarray(body.getchannel("A"))
    ys = np.nonzero(alpha >= 128)[0]
    if not len(ys):
        raise RuntimeError("Body asset has no visible pixels")
    return int(ys.min())


def place_style(
    source: Image.Image,
    style: HairStyle,
    head_top: int,
) -> Image.Image:
    scale = SOURCE_SCALE * style.scale
    size = (
        max(1, round(source.width * scale)),
        max(1, round(source.height * scale)),
    )
    resized = source.resize(size, Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", CANVAS_SIZE, (0, 0, 0, 0))
    x = (CANVAS_SIZE[0] - resized.width) // 2 + style.x_offset
    y = head_top + style.y_offset
    if x < 0 or y < 0 or x + resized.width > CANVAS_SIZE[0] or y + resized.height > CANVAS_SIZE[1]:
        raise RuntimeError(f"Placed style does not fit canvas: {style.style_id}, {resized.size}, {(x, y)}")
    canvas.alpha_composite(resized, (x, y))
    return canvas


def tint(layer: Image.Image, color: tuple[int, int, int]) -> Image.Image:
    alpha = layer.getchannel("A")
    result = Image.new("RGBA", layer.size, (*color, 255))
    result.putalpha(alpha)
    return result


def load_bodies(body_dir: Path) -> dict[str, Image.Image]:
    bodies: dict[str, Image.Image] = {}
    for family in FAMILIES:
        path = body_dir / f"body_{family}.png"
        body = Image.open(path).convert("RGBA")
        if body.size != CANVAS_SIZE:
            raise RuntimeError(f"Unexpected body canvas for {path}: {body.size}")
        bodies[family] = body
    return bodies


def export_layer(
    layer_name: str,
    styles: tuple[HairStyle, ...],
    source_image: Image.Image,
    output_dir: Path,
) -> tuple[dict[str, Image.Image], list[dict[str, object]]]:
    canonical_dir = output_dir / "canonical" / layer_name
    canonical_dir.mkdir(parents=True, exist_ok=True)
    extracted = {style.style_id: extract_style(source_image, style) for style in styles}
    catalog_styles: list[dict[str, object]] = []

    for index, style in enumerate(styles, start=1):
        canonical_filename = f"hair_{layer_name}_{index:02d}_{style.style_id}.png"
        canonical_destination = canonical_dir / canonical_filename
        extracted[style.style_id].save(canonical_destination, format="PNG", optimize=True)
        catalog_styles.append(
            {
                "id": style.style_id,
                "display_name": style.display_name,
                "canonical": canonical_destination.as_posix(),
                "default_offset": [style.x_offset, style.y_offset],
                "default_scale": [SOURCE_SCALE * style.scale, SOURCE_SCALE * style.scale],
                "source": "reference_sheet",
            }
        )
    return extracted, catalog_styles


def create_preview(
    layer_name: str,
    styles: tuple[HairStyle, ...],
    extracted: dict[str, Image.Image],
    bodies: dict[str, Image.Image],
    destination: Path,
) -> None:
    cell_width, cell_height = 220, 300
    label_height = 34
    preview = Image.new(
        "RGB",
        (cell_width * len(styles), cell_height * len(FAMILIES)),
        (13, 22, 28),
    )
    draw = ImageDraw.Draw(preview)

    for row, family in enumerate(FAMILIES):
        body = bodies[family]
        top = body_head_top(body)
        for column, style in enumerate(styles):
            index = column + 1
            hair = place_style(extracted[style.style_id], style, top)
            composite = Image.new("RGBA", CANVAS_SIZE, (20, 33, 40, 255))
            if layer_name == "back":
                composite.alpha_composite(tint(hair, (67, 37, 45)))
                composite.alpha_composite(tint(body, (208, 155, 124)))
            else:
                composite.alpha_composite(tint(body, (208, 155, 124)))
                composite.alpha_composite(tint(hair, (67, 37, 45)))

            crop_top = max(0, top - 24)
            portrait = composite.crop((290, crop_top, 734, min(CANVAS_SIZE[1], crop_top + 555)))
            portrait.thumbnail((cell_width - 18, cell_height - label_height - 12), Image.Resampling.LANCZOS)
            x0, y0 = column * cell_width, row * cell_height
            draw.rectangle(
                (x0 + 4, y0 + 4, x0 + cell_width - 4, y0 + cell_height - 4),
                fill=(24, 37, 44),
                outline=(77, 97, 105),
            )
            preview.paste(portrait.convert("RGB"), (x0 + (cell_width - portrait.width) // 2, y0 + label_height))
            label = f"{family} / {index:02d}"
            draw.text((x0 + 10, y0 + 11), label, fill=(226, 216, 194))

    destination.parent.mkdir(parents=True, exist_ok=True)
    preview.save(destination, format="PNG", optimize=True)


def validate_assets(canonical_paths: list[Path]) -> None:
    for path in canonical_paths:
        image = Image.open(path).convert("RGBA")
        rgba = np.asarray(image)
        alpha = rgba[:, :, 3]
        if not np.any(alpha):
            raise RuntimeError(f"Empty canonical hair asset: {path}")
        if np.any(rgba[alpha == 0, :3]):
            raise RuntimeError(f"Transparent pixels contain nonzero RGB: {path}")

    print(f"validated {len(canonical_paths)} canonical hair assets")


def merge_custom_styles(
    previous_catalog: dict[str, object],
    layer_name: str,
    generated: list[dict[str, object]],
) -> list[dict[str, object]]:
    """Keep workbench-imported entries when rebuilding the reference-sheet assets."""
    generated_ids = {str(style["id"]) for style in generated}
    for style in previous_catalog.get(layer_name, []):
        if isinstance(style, dict) and str(style.get("id", "")) not in generated_ids:
            generated.append(style)
    return generated


def build_fit_profiles(
    catalog: dict[str, object],
    bodies: dict[str, Image.Image],
    profile_path: Path,
) -> dict[str, object]:
    """Add missing defaults without overwriting manual workbench adjustments."""
    payload: dict[str, object] = {}
    if profile_path.exists():
        loaded = json.loads(profile_path.read_text(encoding="utf-8"))
        if isinstance(loaded, dict):
            payload = loaded
    profiles = payload.setdefault("profiles", {})

    for family, body in bodies.items():
        family_profiles = profiles.setdefault(family, {})
        head_top = body_head_top(body)
        for layer_name in ("front", "back"):
            layer_profiles = family_profiles.setdefault(layer_name, {})
            for style in catalog[layer_name]:
                style_id = str(style["id"])
                if style_id in layer_profiles:
                    continue
                offset = style.get("default_offset", [0.0, -6.0])
                scale = style.get("default_scale", [1.3, 1.3])
                layer_profiles[style_id] = {
                    "position": [512.0 + float(offset[0]), head_top + float(offset[1])],
                    "scale": [float(scale[0]), float(scale[1])],
                }

    payload.update(
        {
            "schema_version": 1,
            "canvas": {"width": CANVAS_SIZE[0], "height": CANVAS_SIZE[1]},
            "anchor_convention": "top_center",
            "profiles": profiles,
        }
    )
    profile_path.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    return payload


def main() -> None:
    args = parse_args()
    args.output_dir.mkdir(parents=True, exist_ok=True)
    args.preview_dir.mkdir(parents=True, exist_ok=True)
    bodies = load_bodies(args.body_dir)
    front_source = Image.open(args.front_source).convert("RGB")
    back_source = Image.open(args.back_source).convert("RGB")

    existing_catalog: dict[str, object] = {}
    catalog_path = args.output_dir / "catalog.json"
    if catalog_path.exists():
        loaded = json.loads(catalog_path.read_text(encoding="utf-8"))
        if isinstance(loaded, dict):
            existing_catalog = loaded

    front_extracted, front_catalog = export_layer("front", FRONT_STYLES, front_source, args.output_dir)
    back_extracted, back_catalog = export_layer("back", BACK_STYLES, back_source, args.output_dir)
    front_catalog = merge_custom_styles(existing_catalog, "front", front_catalog)
    back_catalog = merge_custom_styles(existing_catalog, "back", back_catalog)

    catalog = {
        "schema_version": 2,
        "canvas": {"width": CANVAS_SIZE[0], "height": CANVAS_SIZE[1]},
        "horizontal_center": 512,
        "draw_order": ["hair_back", "body", "face", "hair_front"],
        "families": list(FAMILIES),
        "front": front_catalog,
        "back": back_catalog,
    }
    catalog_path.write_text(
        json.dumps(catalog, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    build_fit_profiles(catalog, bodies, args.output_dir / "fit_profiles.json")

    create_preview(
        "front",
        FRONT_STYLES,
        front_extracted,
        bodies,
        args.preview_dir / "hair_front_fit_preview.png",
    )
    create_preview(
        "back",
        BACK_STYLES,
        back_extracted,
        bodies,
        args.preview_dir / "hair_back_fit_preview.png",
    )
    canonical_paths = sorted((args.output_dir / "canonical").glob("**/*.png"))
    validate_assets(canonical_paths)
    print(f"catalog: {catalog_path}")
    print(f"profiles: {args.output_dir / 'fit_profiles.json'}")


if __name__ == "__main__":
    main()
