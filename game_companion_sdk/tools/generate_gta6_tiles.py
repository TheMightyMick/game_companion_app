#!/usr/bin/env python3
"""Slice a high-resolution Leonida source map into GTA 6 XYZ tiles (z=5, z=6).

Coordinate alignment matches `game_companion_sdk/lib/sdk/registry/game_registry.dart`:
- World grid: CrsSimple with `mapSize = 4.0`, x in [-16384, +16384], y in [-16384, +16384]
- Tiles per axis at zoom z: N = 4 * (2 ** z)  (z=5 -> 128, z=6 -> 256)
- Active Leonida coverage bounds:
    leftX   = -12032.0
    topY    =  12032.0
    rightX  =   5120.0
    bottomY = -10112.0
- Default URL/output layout: `{output}/{z}/{y}/{x}.jpg`
  matching `https://themightymick.github.io/gta6-map-tiles/day/{z}/{y}/{x}.jpg`
- Solid/near-uniform ocean tiles (#3090B0) are skipped to keep GitHub Pages light;
  the Flutter app falls back cleanly via `retainAncestorsOnTileError: true`.
"""

from __future__ import annotations

import argparse
import math
import os
import sys
from pathlib import Path
from typing import Iterable, Tuple

WORLD_LEFT_X = -16384.0
WORLD_TOP_Y = 16384.0
WORLD_SIZE = 32768.0
DEFAULT_BOUNDS = (-12032.0, 12032.0, 5120.0, -10112.0)
DEFAULT_OCEAN_HEX = "#3090B0"


def parse_hex_rgb(hex_color: str) -> Tuple[int, int, int]:
    cleaned = hex_color.strip().lstrip("#")
    if len(cleaned) != 6:
        raise ValueError(f"Expected 6-digit hex color (e.g. #3090B0), got: {hex_color!r}")
    return (int(cleaned[0:2], 16), int(cleaned[2:4], 16), int(cleaned[4:6], 16))


def parse_bounds(raw: str) -> Tuple[float, float, float, float]:
    parts = [float(p.strip()) for p in raw.split(",")]
    if len(parts) != 4:
        raise ValueError("Bounds must be 4 comma-separated numbers: leftX,topY,rightX,bottomY")
    left_x, top_y, right_x, bottom_y = parts
    if right_x <= left_x or top_y <= bottom_y:
        raise ValueError(
            f"Invalid bounds ({left_x}, {top_y}, {right_x}, {bottom_y}): "
            "require rightX > leftX and topY > bottomY"
        )
    return (left_x, top_y, right_x, bottom_y)


def parse_zooms(raw: str) -> list[int]:
    zooms: list[int] = []
    for token in raw.split(","):
        token = token.strip()
        if not token:
            continue
        z = int(token)
        if z < 0 or z > 8:
            raise ValueError(f"Zoom level out of supported range [0..8]: {z}")
        if z not in zooms:
            zooms.append(z)
    if not zooms:
        raise ValueError("At least one zoom level must be provided via --zooms")
    return zooms


def tile_range_for_bounds(
    z: int, bounds: Tuple[float, float, float, float]
) -> Tuple[int, int, int, int]:
    """Return inclusive (x_min, x_max, y_min, y_max) tile indices intersecting bounds."""
    left_x, top_y, right_x, bottom_y = bounds
    grid_count = 4 * (1 << z)
    tile_world_span = WORLD_SIZE / grid_count

    x_min = max(0, math.floor((left_x - WORLD_LEFT_X) / tile_world_span))
    x_max = min(grid_count - 1, math.ceil((right_x - WORLD_LEFT_X) / tile_world_span) - 1)
    y_min = max(0, math.floor((WORLD_TOP_Y - top_y) / tile_world_span))
    y_max = min(grid_count - 1, math.ceil((WORLD_TOP_Y - bottom_y) / tile_world_span) - 1)
    return (x_min, x_max, y_min, y_max)


def is_solid_ocean_tile(
    tile_img,
    ocean_rgb: Tuple[int, int, int],
    color_tolerance: float,
    max_stddev: float,
) -> bool:
    """Return True when a tile is effectively uniform ocean color."""
    from PIL import ImageStat

    stat = ImageStat.Stat(tile_img)
    mean_rgb = stat.mean[:3]
    stddev_rgb = stat.stddev[:3]
    max_channel_delta = max(abs(mean_rgb[i] - ocean_rgb[i]) for i in range(3))
    max_channel_std = max(stddev_rgb)
    return max_channel_delta <= color_tolerance and max_channel_std <= max_stddev


def generate_tiles(
    input_path: Path,
    output_dir: Path,
    zooms: Iterable[int],
    tile_format: str,
    quality: int,
    layout: str,
    tile_size: int,
    bounds: Tuple[float, float, float, float],
    ocean_rgb: Tuple[int, int, int],
    ocean_tolerance: float,
    ocean_max_stddev: float,
    skip_ocean: bool,
    dry_run: bool,
) -> None:
    left_x, top_y, right_x, bottom_y = bounds
    bounds_w = right_x - left_x
    bounds_h = top_y - bottom_y

    if dry_run:
        for z in zooms:
            x_min, x_max, y_min, y_max = tile_range_for_bounds(z, bounds)
            total = (x_max - x_min + 1) * (y_max - y_min + 1)
            print(
                f"[dry-run] z={z}: x={x_min}..{x_max}, y={y_min}..{y_max} "
                f"({total} candidate tiles, layout={layout}, ext=.{tile_format})"
            )
        return

    try:
        from PIL import Image
    except ImportError as exc:
        raise SystemExit(
            "Pillow is required to slice tiles. Install it with: pip install pillow"
        ) from exc

    Image.MAX_IMAGE_PIXELS = None  # Support ultra-high-res map source images safely.

    src = Image.open(input_path).convert("RGB")
    src_w, src_h = src.size
    print(f"Loaded source map: {input_path} ({src_w}x{src_h})")

    written_total = 0
    skipped_ocean_total = 0
    bytes_total = 0

    ext = "jpg" if tile_format == "jpg" else tile_format
    pil_format = {"jpg": "JPEG", "webp": "WEBP", "png": "PNG"}[tile_format]

    for z in zooms:
        grid_count = 4 * (1 << z)
        tile_world_span = WORLD_SIZE / grid_count
        x_min, x_max, y_min, y_max = tile_range_for_bounds(z, bounds)
        z_written = 0
        z_skipped = 0

        for y in range(y_min, y_max + 1):
            tile_top_y = WORLD_TOP_Y - y * tile_world_span
            tile_bottom_y = tile_top_y - tile_world_span

            # Vertical intersection between this tile and the source image bounds
            inter_top = min(tile_top_y, top_y)
            inter_bottom = max(tile_bottom_y, bottom_y)
            if inter_top <= inter_bottom:
                continue

            for x in range(x_min, x_max + 1):
                tile_left_x = WORLD_LEFT_X + x * tile_world_span
                tile_right_x = tile_left_x + tile_world_span

                inter_left = max(tile_left_x, left_x)
                inter_right = min(tile_right_x, right_x)
                if inter_right <= inter_left:
                    continue

                # Source pixel crop box for the overlapping region
                sx0 = (inter_left - left_x) / bounds_w * src_w
                sx1 = (inter_right - left_x) / bounds_w * src_w
                sy0 = (top_y - inter_top) / bounds_h * src_h
                sy1 = (top_y - inter_bottom) / bounds_h * src_h

                crop_box = (
                    max(0, min(src_w, int(round(sx0)))),
                    max(0, min(src_h, int(round(sy0)))),
                    max(0, min(src_w, int(round(sx1)))),
                    max(0, min(src_h, int(round(sy1)))),
                )
                if crop_box[2] <= crop_box[0] or crop_box[3] <= crop_box[1]:
                    continue

                # Destination rectangle inside the 256x256 tile
                dx0 = int(round((inter_left - tile_left_x) / tile_world_span * tile_size))
                dx1 = int(round((inter_right - tile_left_x) / tile_world_span * tile_size))
                dy0 = int(round((tile_top_y - inter_top) / tile_world_span * tile_size))
                dy1 = int(round((tile_top_y - inter_bottom) / tile_world_span * tile_size))
                dest_w = max(1, dx1 - dx0)
                dest_h = max(1, dy1 - dy0)

                cropped = src.crop(crop_box).resize(
                    (dest_w, dest_h), resample=Image.Resampling.LANCZOS
                )

                if dx0 == 0 and dy0 == 0 and dest_w == tile_size and dest_h == tile_size:
                    tile = cropped
                else:
                    tile = Image.new("RGB", (tile_size, tile_size), ocean_rgb)
                    tile.paste(cropped, (dx0, dy0))

                if skip_ocean and is_solid_ocean_tile(
                    tile,
                    ocean_rgb=ocean_rgb,
                    color_tolerance=ocean_tolerance,
                    max_stddev=ocean_max_stddev,
                ):
                    z_skipped += 1
                    continue

                if layout == "zyx":
                    tile_path = output_dir / str(z) / str(y) / f"{x}.{ext}"
                else:
                    tile_path = output_dir / str(z) / str(x) / f"{y}.{ext}"

                tile_path.parent.mkdir(parents=True, exist_ok=True)
                save_kwargs = {}
                if pil_format == "JPEG":
                    save_kwargs = {"quality": quality, "optimize": True, "progressive": True}
                elif pil_format == "WEBP":
                    save_kwargs = {"quality": quality, "method": 4}
                elif pil_format == "PNG":
                    save_kwargs = {"optimize": True}

                tile.save(tile_path, format=pil_format, **save_kwargs)
                z_written += 1
                bytes_total += os.path.getsize(tile_path)

        written_total += z_written
        skipped_ocean_total += z_skipped
        print(
            f"z={z}: wrote {z_written} tiles, skipped {z_skipped} solid-ocean tiles "
            f"(x={x_min}..{x_max}, y={y_min}..{y_max})"
        )

    size_mb = bytes_total / (1024 * 1024)
    print(
        f"Done: {written_total} tiles written ({size_mb:.2f} MB), "
        f"{skipped_ocean_total} solid-ocean tiles skipped."
    )


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description=(
            "Slice a high-res GTA 6 (Leonida) source image into 256x256 XYZ tiles "
            "aligned to game_registry.dart's CrsSimple grid."
        )
    )
    parser.add_argument(
        "--input",
        required=True,
        type=Path,
        help="Path to the high-resolution Leonida source image covering --bounds.",
    )
    parser.add_argument(
        "--output",
        required=True,
        type=Path,
        help="Target tile layer directory (e.g. ../gta6-map-tiles/day).",
    )
    parser.add_argument(
        "--zooms",
        default="5",
        help="Comma-separated zoom levels to generate (default: '5'; e.g. '5,6').",
    )
    parser.add_argument(
        "--format",
        choices=("jpg", "webp", "png"),
        default="jpg",
        help="Output tile image format (default: jpg, matching day/{z}/{y}/{x}.jpg).",
    )
    parser.add_argument(
        "--quality",
        type=int,
        default=88,
        help="Encoder quality for jpg/webp tiles (default: 88).",
    )
    parser.add_argument(
        "--layout",
        choices=("zyx", "zxy"),
        default="zyx",
        help="Directory layout: zyx -> {z}/{y}/{x}.{ext} (default) or zxy -> {z}/{x}/{y}.{ext}.",
    )
    parser.add_argument(
        "--tile-size",
        type=int,
        default=256,
        help="Tile width/height in pixels (default: 256).",
    )
    parser.add_argument(
        "--bounds",
        default=",".join(str(int(v)) for v in DEFAULT_BOUNDS),
        help=(
            "World bounds covered by the input image as leftX,topY,rightX,bottomY "
            "(default: -12032,12032,5120,-10112)."
        ),
    )
    parser.add_argument(
        "--ocean-hex",
        default=DEFAULT_OCEAN_HEX,
        help=f"Ocean background color for skipping uniform ocean tiles (default: {DEFAULT_OCEAN_HEX}).",
    )
    parser.add_argument(
        "--ocean-tolerance",
        type=float,
        default=12.0,
        help="Max per-channel mean RGB delta from --ocean-hex to treat a tile as ocean (default: 12.0).",
    )
    parser.add_argument(
        "--ocean-max-stddev",
        type=float,
        default=3.5,
        help="Max per-channel RGB stddev to treat a tile as uniform ocean (default: 3.5).",
    )
    parser.add_argument(
        "--no-skip-ocean",
        action="store_true",
        help="Write all tiles including uniform ocean tiles.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Print tile index ranges and counts without reading/writing images.",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)

    bounds = parse_bounds(args.bounds)
    zooms = parse_zooms(args.zooms)
    ocean_rgb = parse_hex_rgb(args.ocean_hex)

    if not args.dry_run and not args.input.is_file():
        parser.error(f"Input image not found: {args.input}")

    generate_tiles(
        input_path=args.input,
        output_dir=args.output,
        zooms=zooms,
        tile_format=args.format,
        quality=args.quality,
        layout=args.layout,
        tile_size=args.tile_size,
        bounds=bounds,
        ocean_rgb=ocean_rgb,
        ocean_tolerance=args.ocean_tolerance,
        ocean_max_stddev=args.ocean_max_stddev,
        skip_ocean=not args.no_skip_ocean,
        dry_run=args.dry_run,
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
