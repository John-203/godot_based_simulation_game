"""Extract six reusable body silhouettes from two chroma-key reference sheets.

The output is deterministic: source silhouettes are isolated without redrawing,
placed on a shared 1024x1536 canvas, centered horizontally, and aligned to the
same foot baseline. Solid white RGB makes the masks easy to tint in Godot.
"""

from __future__ import annotations

import argparse
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw


CANVAS_SIZE = (1024, 1536)
FOOT_BASELINE = 1480
SOURCE_SCALE = 1.30
BODY_FILL = (255, 255, 255)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("--female-source", type=Path, required=True)
    parser.add_argument("--male-source", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--preview", type=Path, required=True)
    return parser.parse_args()


def largest_component(mask: np.ndarray) -> np.ndarray:
    """Return only the largest 8-connected component of a binary mask."""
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
                    if not visited[ny, nx] and mask[ny, nx]:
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
    """Build a clean alpha matte from the source's green-dominance channel."""
    rgb = np.asarray(image.convert("RGB"), dtype=np.int16)
    dominance = rgb[:, :, 1] - np.maximum(rgb[:, :, 0], rgb[:, :, 2])

    # Both supplied sheets are strongly bimodal: low dominance is the gray body,
    # high dominance is the neon green backdrop. Percentiles make the extraction
    # tolerant of their different green values.
    foreground = float(np.percentile(dominance, 20))
    background = float(np.percentile(dominance, 80))
    normalized = np.clip(
        (background - dominance.astype(np.float32)) / (background - foreground),
        0.0,
        1.0,
    )

    # Tight smoothstep removes background haze while retaining a narrow source
    # antialias transition at the silhouette boundary.
    normalized = np.clip((normalized - 0.12) / 0.76, 0.0, 1.0)
    normalized = normalized * normalized * (3.0 - 2.0 * normalized)
    return normalized


def extract_family(
    image: Image.Image,
    alpha: np.ndarray,
    x_start: int,
    x_end: int,
) -> Image.Image:
    local_alpha = alpha[:, x_start:x_end]
    component = largest_component(local_alpha >= 0.5)
    if not component.any():
        raise RuntimeError(f"No body silhouette found in x range {x_start}:{x_end}")

    # Use the extracted component as a solid mask. The source silhouettes are
    # concept masks rather than painted texture; preserving their small internal
    # color fluctuations as alpha would make the reusable body layer translucent.
    # Lanczos scaling below supplies the only antialias transition we need.
    selected_alpha = component.astype(np.uint8) * 255

    ys, xs = np.nonzero(selected_alpha)
    left, right = int(xs.min()), int(xs.max()) + 1
    top, bottom = int(ys.min()), int(ys.max()) + 1
    cropped = selected_alpha[top:bottom, left:right]

    alpha_image = Image.fromarray(cropped, mode="L")
    scaled_size = (
        max(1, round(alpha_image.width * SOURCE_SCALE)),
        max(1, round(alpha_image.height * SOURCE_SCALE)),
    )
    alpha_image = alpha_image.resize(scaled_size, Image.Resampling.LANCZOS)

    body = Image.new("RGBA", scaled_size, (*BODY_FILL, 255))
    body.putalpha(alpha_image)

    canvas = Image.new("RGBA", CANVAS_SIZE, (0, 0, 0, 0))
    x = (CANVAS_SIZE[0] - body.width) // 2
    y = FOOT_BASELINE - body.height + 1
    if x < 0 or y < 0 or x + body.width > CANVAS_SIZE[0]:
        raise RuntimeError(f"Extracted body does not fit shared canvas: {body.size}")
    canvas.alpha_composite(body, (x, y))
    return canvas


def process_sheet(
    source: Path,
    gender: str,
    cuts: tuple[int, int],
    output_dir: Path,
) -> list[Path]:
    image = Image.open(source).convert("RGB")
    alpha = source_alpha(image)
    boundaries = (0, cuts[0], cuts[1], image.width)
    output_paths: list[Path] = []

    for index, size_name in enumerate(("small", "medium", "large")):
        body = extract_family(image, alpha, boundaries[index], boundaries[index + 1])
        path = output_dir / f"body_{gender}_{size_name}.png"
        body.save(path, format="PNG", optimize=True)
        output_paths.append(path)
    return output_paths


def create_preview(paths: list[Path], destination: Path) -> None:
    cell_width, cell_height = 340, 500
    preview = Image.new("RGB", (cell_width * 3, cell_height * 2), (15, 23, 29))
    draw = ImageDraw.Draw(preview)
    labels = [
        "FEMALE / SMALL",
        "FEMALE / MEDIUM",
        "FEMALE / LARGE",
        "MALE / SMALL",
        "MALE / MEDIUM",
        "MALE / LARGE",
    ]

    for index, (path, label) in enumerate(zip(paths, labels)):
        row, column = divmod(index, 3)
        x0, y0 = column * cell_width, row * cell_height
        draw.rectangle(
            (x0 + 8, y0 + 8, x0 + cell_width - 8, y0 + cell_height - 8),
            fill=(25, 37, 44),
            outline=(83, 101, 107),
        )
        body = Image.open(path).convert("RGBA")
        body.thumbnail((300, 430), Image.Resampling.LANCZOS)
        x = x0 + (cell_width - body.width) // 2
        y = y0 + 42
        preview.paste(body, (x, y), body)
        draw.text((x0 + 16, y0 + 16), label, fill=(222, 210, 184))
        baseline_y = y0 + 472
        draw.line((x0 + 20, baseline_y, x0 + cell_width - 20, baseline_y), fill=(103, 121, 124))

    destination.parent.mkdir(parents=True, exist_ok=True)
    preview.save(destination, format="PNG", optimize=True)


def main() -> None:
    args = parse_args()
    args.output_dir.mkdir(parents=True, exist_ok=True)

    female = process_sheet(args.female_source, "female", (280, 565), args.output_dir)
    male = process_sheet(args.male_source, "male", (275, 572), args.output_dir)
    outputs = female + male
    create_preview(outputs, args.preview)

    for path in outputs:
        with Image.open(path) as image:
            alpha = np.asarray(image.getchannel("A"))
            visible = np.nonzero(alpha)
            bbox = (
                int(visible[1].min()),
                int(visible[0].min()),
                int(visible[1].max()) + 1,
                int(visible[0].max()) + 1,
            )
            print(f"{path}: {image.size}, bbox={bbox}, alpha={int(alpha.min())}..{int(alpha.max())}")
    print(f"preview: {args.preview}")


if __name__ == "__main__":
    main()
