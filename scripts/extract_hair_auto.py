"""从纯色背景参考图自动提取发型素材，无需写死每个发型的位置。

背景色自动从图片边缘采样（也可手动指定），前景通过连通域分析识别，
相邻碎发按半径合并，每个发型导出为一张紧凑裁剪、白色可染色 PNG，
并生成 manifest.json 记录来源与尺寸。
"""

from __future__ import annotations

import argparse
import json
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HAIR_FILL = (255, 255, 255)
EDGE_KEEP_RADIUS = 3

# ===== 配置区：直接改这里，然后 python extract_hair_auto.py 即可运行 =====
PROJECT_ROOT = Path(__file__).resolve().parent.parent

# 输入 PNG 文件或文件夹，可写多个：[Path(r"C:/ref/a.png"), PROJECT_ROOT / "source_images"]
INPUT_PATHS: list[Path] = [PROJECT_ROOT / "source_images"]
OUTPUT_DIR = PROJECT_ROOT / "previews" / "hair_imported"
PREVIEW_PATH = PROJECT_ROOT / "previews" / "hair_auto_preview.png"
NAME_PREFIX = "hair"
BACKGROUND: tuple[int, int, int] | None = None  # 如 (34, 177, 76)；None 表示自动从边缘采样
MERGE_RADIUS = 6
MIN_AREA = 600
PAD = 3
# =======================================================================

def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="自动提取纯色背景图中的发型素材（默认值见顶部配置区）")
    parser.add_argument("--inputs", type=Path, nargs="+", default=INPUT_PATHS,
                        help="输入 PNG 文件或文件夹，可传多个")
    parser.add_argument("--output-dir", type=Path, default=OUTPUT_DIR,
                        help="输出目录（PNG 素材 + manifest.json）")
    parser.add_argument("--preview", type=Path, default=PREVIEW_PATH,
                        help="预览拼图输出路径")
    parser.add_argument("--name-prefix", default=NAME_PREFIX,
                        help="输出文件名前缀")
    parser.add_argument("--background", type=int, nargs=3, metavar=("R", "G", "B"), default=BACKGROUND,
                        help="手动指定背景色，缺省时自动从边缘采样")
    parser.add_argument("--merge-radius", type=int, default=MERGE_RADIUS,
                        help="相邻碎发合并半径（像素）")
    parser.add_argument("--min-area", type=int, default=MIN_AREA,
                        help="最小有效区域面积（像素）")
    parser.add_argument("--pad", type=int, default=PAD, help="裁剪边缘留白")
    args = parser.parse_args()
    args.inputs = [path if path.is_absolute() else PROJECT_ROOT / path for path in args.inputs]
    if not args.output_dir.is_absolute():
        args.output_dir = PROJECT_ROOT / args.output_dir
    if not args.preview.is_absolute():
        args.preview = PROJECT_ROOT / args.preview
    return args

def collect_input_files(inputs: list[Path]) -> list[Path]:
    files: list[Path] = []
    for item in inputs:
        if item.is_dir():
            files.extend(sorted(p for p in item.iterdir() if p.suffix.lower() == ".png"))
        elif item.is_file() and item.suffix.lower() == ".png":
            files.append(item)
        else:
            raise RuntimeError(f"输入不存在或不是 PNG: {item}")
    if not files:
        raise RuntimeError("没有找到任何输入 PNG")
    return files

def border_background(rgb: np.ndarray) -> np.ndarray:
    frame = np.concatenate([rgb[0], rgb[-1], rgb[:, 0], rgb[:, -1]])
    return np.median(frame, axis=0)

def otsu_threshold(values: np.ndarray) -> float:
    low = float(values.min())
    high = float(values.max())
    if high <= low + 1e-6:
        return low + 1.0
    histogram, _ = np.histogram(values, bins=256, range=(low, high))
    centers = low + (np.arange(256) + 0.5) * (high - low) / 256.0
    probabilities = histogram.astype(np.float64) / values.size
    weight_left = np.cumsum(probabilities)
    weight_right = 1.0 - weight_left
    cum_mean = np.cumsum(probabilities * centers)
    total_mean = cum_mean[-1]
    mean_left = np.divide(cum_mean, weight_left, out=np.zeros(256), where=weight_left > 0)
    mean_right = np.divide(total_mean - cum_mean, weight_right, out=np.zeros(256), where=weight_right > 0)
    variance = weight_left * weight_right * (mean_left - mean_right) ** 2
    return float(centers[int(np.argmax(variance))])

def background_alpha(rgb: np.ndarray, background: np.ndarray) -> np.ndarray:
    distance = np.linalg.norm(rgb - background, axis=2)
    threshold = otsu_threshold(distance)
    low, high = threshold * 0.5, threshold * 1.5
    if high - low < 1e-6:
        high = low + 1.0
    alpha = np.clip((distance - low) / (high - low), 0.0, 1.0)
    return alpha * alpha * (3.0 - 2.0 * alpha)

def dilate(mask: np.ndarray, radius: int) -> np.ndarray:
    result = mask.copy()
    for _ in range(max(0, radius)):
        grown = result.copy()
        grown[1:, :] |= result[:-1, :]
        grown[:-1, :] |= result[1:, :]
        grown[:, 1:] |= result[:, :-1]
        grown[:, :-1] |= result[:, 1:]
        grown[1:, 1:] |= result[:-1, :-1]
        grown[:-1, :-1] |= result[1:, 1:]
        grown[1:, :-1] |= result[:-1, 1:]
        grown[:-1, 1:] |= result[1:, :-1]
        result = grown
    return result

def label_components(mask: np.ndarray) -> list[np.ndarray]:
    height, width = mask.shape
    visited = np.zeros_like(mask, dtype=bool)
    components: list[np.ndarray] = []
    for y, x in zip(*np.nonzero(mask)):
        if visited[y, x]:
            continue
        visited[y, x] = True
        queue: deque[tuple[int, int]] = deque([(int(y), int(x))])
        region = np.zeros_like(mask, dtype=bool)
        while queue:
            cy, cx = queue.popleft()
            region[cy, cx] = True
            for ny in range(max(0, cy - 1), min(height, cy + 2)):
                for nx in range(max(0, cx - 1), min(width, cx + 2)):
                    if mask[ny, nx] and not visited[ny, nx]:
                        visited[ny, nx] = True
                        queue.append((ny, nx))
        components.append(region)
    return components

def extract_component(alpha: np.ndarray, region: np.ndarray, pad: int) -> Image.Image:
    keep = dilate(region, EDGE_KEEP_RADIUS)
    ys, xs = np.nonzero(keep)
    left = max(0, int(xs.min()) - pad)
    top = max(0, int(ys.min()) - pad)
    right = min(alpha.shape[1], int(xs.max()) + pad + 1)
    bottom = min(alpha.shape[0], int(ys.max()) + pad + 1)
    crop = np.clip(alpha[top:bottom, left:right] * keep[top:bottom, left:right], 0.0, 1.0)
    alpha_bytes = np.round(crop * 255.0).astype(np.uint8)
    rgba = np.zeros((*alpha_bytes.shape, 4), dtype=np.uint8)
    rgba[alpha_bytes > 0, :3] = HAIR_FILL
    rgba[:, :, 3] = alpha_bytes
    return Image.fromarray(rgba, mode="RGBA")

def find_styles(alpha: np.ndarray, args: argparse.Namespace) -> list[dict[str, object]]:
    binary = alpha >= 0.5
    if not binary.any():
        return []
    merged = dilate(binary, args.merge_radius)
    candidates: list[tuple[int, tuple[int, int, int, int], np.ndarray]] = []
    for region in label_components(merged):
        area = int(np.count_nonzero(region & binary))
        if area < args.min_area:
            continue
        ys, xs = np.nonzero(region)
        box = (int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1)
        candidates.append((area, box, region))

    heights = [box[3] - box[1] for _, box, _ in candidates]
    band = max(24, int(np.median(heights) * 0.6))
    candidates.sort(key=lambda item: (((item[1][1] + item[1][3]) // 2) // band, item[1][0]))

    styles: list[dict[str, object]] = []
    for area, box, region in candidates:
        styles.append(
            {
                "source_box": list(box),
                "core_area": area,
                "image": extract_component(alpha, region, args.pad),
            }
        )
    return styles

def create_preview(records: list[dict[str, object]], destination: Path) -> None:
    cell_width, cell_height = 200, 250
    columns = min(6, max(1, len(records)))
    rows = (len(records) + columns - 1) // columns
    preview = Image.new("RGB", (cell_width * columns, cell_height * rows), (13, 22, 28))
    draw = ImageDraw.Draw(preview)
    for index, record in enumerate(records):
        row, column = divmod(index, columns)
        x0, y0 = column * cell_width, row * cell_height
        draw.rectangle(
            (x0 + 4, y0 + 4, x0 + cell_width - 4, y0 + cell_height - 4),
            fill=(24, 37, 44),
            outline=(77, 97, 105),
        )
        thumb: Image.Image = record["image"].copy()
        thumb.thumbnail((cell_width - 24, cell_height - 46), Image.Resampling.LANCZOS)
        preview.paste(
            thumb,
            (x0 + (cell_width - thumb.width) // 2, y0 + (cell_height - thumb.height) // 2 + 14),
            thumb,
        )
        draw.text((x0 + 8, y0 + 8), str(record["file"]), fill=(226, 216, 194))
    destination.parent.mkdir(parents=True, exist_ok=True)
    preview.save(destination, format="PNG", optimize=True)

def main() -> None:
    args = parse_args()
    args.output_dir.mkdir(parents=True, exist_ok=True)
    records: list[dict[str, object]] = []

    for source in collect_input_files(args.inputs):
        rgb = np.asarray(Image.open(source).convert("RGB"), dtype=np.float32)
        background = np.asarray(args.background, dtype=np.float32) if args.background else border_background(rgb)
        alpha = background_alpha(rgb, background)
        styles = find_styles(alpha, args)
        if not styles:
            print(f"警告: {source.name} 未检测到前景区域，已跳过")
            continue
        print(f"{source.name}: 检测到 {len(styles)} 个发型区域")
        for style in styles:
            index = len(records) + 1
            filename = f"{args.name_prefix}_{index:02d}.png"
            image: Image.Image = style["image"]
            image.save(args.output_dir / filename, format="PNG", optimize=True)
            records.append(
                {
                    "file": filename,
                    "source": source.name,
                    "source_box": style["source_box"],
                    "size": [image.width, image.height],
                    "core_area": style["core_area"],
                    "image": image,
                }
            )

    if not records:
        raise RuntimeError("所有输入都没有检测到可用素材")

    manifest = {
        "schema_version": 1,
        "fill": list(HAIR_FILL),
        "naming": f"{args.name_prefix}_NN.png",
        "assets": [{k: v for k, v in record.items() if k != "image"} for record in records],
    }
    manifest_path = args.output_dir / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    create_preview(records, args.preview)

    for path in sorted(args.output_dir.glob("*.png")):
        rgba = np.asarray(Image.open(path).convert("RGBA"))
        alpha = rgba[:, :, 3]
        if not np.any(alpha):
            raise RuntimeError(f"空素材: {path}")
        if np.any(rgba[alpha == 0, :3]):
            raise RuntimeError(f"透明像素带非黑 RGB: {path}")

    print(f"共输出 {len(records)} 个发型素材 -> {args.output_dir}")
    print(f"manifest: {manifest_path}")
    print(f"preview: {args.preview}")

if __name__ == "__main__":
    main()