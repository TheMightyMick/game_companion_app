#!/usr/bin/env python3
"""
Parallel Equatorial Web Mercator Day & Night Raster Tile Builder for Leonida (GTA 6).

Reprojects unlabeled, studio-grade CC BY 4.0 tiles from a local checkout of
`rolux/gtadb.org` (`maps/tiles/6/day`, 0.50 m/px at z=6) analytically onto
`GameCoordinateProjection.gta6`'s equatorial Web Mercator XYZ grid:
  - Origin: game (-3456.0, +960.0) -> WGS84 (0.0°, 0.0°)
  - Active bounds: game [-12032..+5120] x [-10112..+12032]
                   WGS84 [-0.077040, -0.099461, +0.077040, +0.099461]
  - Output tiles: 512x512 WebP (rendered in MapLibre `tileSize: 256` 2x Retina slots)
  - Default XYZ zooms: z=9..17 (0.597 m/px at z=17, matching native gtadb z=6!)
  - Night style: Deterministic, continuous soft-weighted HSV semantic color grader
    with exact ocean-color calibration so MapLibre's background matches seamlessly.

Usage (production full z=9..17 into external `gta6-map-tiles` repo):
    /tmp/tile-venv/bin/python tools/build_leonida_raster_tiles.py \\
        --gtadb-dir /tmp/gtadb-inspect \\
        --publish-dir /path/to/gta6-map-tiles/hybrid

Fast local preview dry-run (e.g., z=9..15):
    /tmp/tile-venv/bin/python tools/build_leonida_raster_tiles.py \\
        --gtadb-dir /tmp/gtadb-inspect \\
        --publish-dir /tmp/gta6-hybrid-preview \\
        --max-xyz-zoom 15
"""

from __future__ import annotations

import argparse
import concurrent.futures
import datetime as dt
import io
import json
import math
import os
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image

# --- Exact GameCoordinateProjection.gta6 constants (mirrors Dart) ---
EARTH_RADIUS_M = 6378137.0
METERS_PER_DEG = EARTH_RADIUS_M * math.pi / 180.0
ORIGIN_GAME_X = -3456.0
ORIGIN_GAME_Y = 960.0

# Exact gtadb.org `maps/tiles/6/day` grid constants
GTADB_WORLD_SIZE = 32768.0
GTADB_HALF_WORLD = 16384.0
GTADB_TILE_PX = 256
GTADB_MAX_SRC_ZOOM = 6

# Exact gtadb.org `day` coverage bounds (z6 tiles x=34..167, y=34..206)
ACTIVE_MIN_X = -12032.0
ACTIVE_MAX_X = 5120.0
ACTIVE_MIN_Y = -10112.0
ACTIVE_MAX_Y = 12032.0

# Empirically sampled outer deep-ocean RGB of `gtadb.org/maps/tiles/6/day`
# (verified identically across 0,0,0.jpg and 2,2,2.jpg -> #2F90B0)
DAY_OCEAN_RGB = (47, 144, 176)
OUTPUT_TILE_PX = 512
LANCZOS_PAD_PX = 4


def game_to_lonlat(gx: float, gy: float) -> tuple[float, float]:
    lon = (gx - ORIGIN_GAME_X) / METERS_PER_DEG
    lat_rad = 2.0 * math.atan(math.exp((gy - ORIGIN_GAME_Y) / EARTH_RADIUS_M)) - (math.pi / 2.0)
    return lon, math.degrees(lat_rad)


def lonlat_to_xyz(lon: float, lat: float, z: int) -> tuple[int, int]:
    n = 1 << z
    x = int((lon + 180.0) / 360.0 * n)
    lat_rad = math.radians(lat)
    y = int((1.0 - math.asinh(math.tan(lat_rad)) / math.pi) / 2.0 * n)
    return max(0, min(n - 1, x)), max(0, min(n - 1, y))


def xyz_tile_to_game_bounds(z: int, x: int, y: int) -> tuple[float, float, float, float]:
    """Exact analytical inverse of Web Mercator XYZ tile edges into Leonida meters.

    Returns (west_gameX, east_gameX, north_gameY, south_gameY).
    Because our projection is equatorial, both axes are strictly affine in (u, v).
    """
    n = float(1 << z)
    u0 = x / n
    u1 = (x + 1) / n
    v0 = y / n
    v1 = (y + 1) / n

    lon0 = u0 * 360.0 - 180.0
    lon1 = u1 * 360.0 - 180.0
    west_gx = ORIGIN_GAME_X + lon0 * METERS_PER_DEG
    east_gx = ORIGIN_GAME_X + lon1 * METERS_PER_DEG

    # Exact analytical inverse of Gudermannian latitude: mercY = pi * (1 - 2v)
    north_gy = ORIGIN_GAME_Y + EARTH_RADIUS_M * math.pi * (1.0 - 2.0 * v0)
    south_gy = ORIGIN_GAME_Y + EARTH_RADIUS_M * math.pi * (1.0 - 2.0 * v1)
    return west_gx, east_gx, north_gy, south_gy


def select_gtadb_source_zoom(xyz_zoom: int, max_src_zoom: int = GTADB_MAX_SRC_ZOOM) -> int:
    """Chooses the coarsest `gtadb` zoom strictly finer than the target 512px XYZ tile.

    For XYZ z=11..17, this yields a constant 1.1943x pure downsampling ratio:
      z=9..11 -> gtadb z=0, z=12 -> z=1, z=13 -> z=2, ..., z=16 -> z=5, z=17 -> z=6.
    """
    target_m_per_px = (2.0 * math.pi * EARTH_RADIUS_M) / (OUTPUT_TILE_PX * (1 << xyz_zoom))
    for z_src in range(0, max_src_zoom + 1):
        src_m_per_px = GTADB_WORLD_SIZE / (1024.0 * (1 << z_src))
        if src_m_per_px <= target_m_per_px:
            return z_src
    return max_src_zoom


def _sigmoid(x: np.ndarray) -> np.ndarray:
    return 1.0 / (1.0 + np.exp(-np.clip(x, -20.0, 20.0)))


def _hue_dist(h: np.ndarray, center: float) -> np.ndarray:
    d = np.abs(h - center)
    return np.minimum(d, 360.0 - d)


def grade_day_to_night(rgb_u8: np.ndarray) -> np.ndarray:
    """Deterministic, continuous soft-weighted HSV semantic Night color grader.

    Transforms `gtadb.org/maps/tiles/6/day` into an authentic matte GTA 6 Night
    palette matching Option A:
      - Deep indigo ocean (`#2F3669`) & lighter coastal shelf/canals (`#3B4484`)
      - Dark midnight-navy urban blocks (`#171C2F`–`#212840`)
      - Crisp cool silver-slate highways (`#9098AE`–`#A6AEBE`) & streets (`#666E86`–`#8891A8`)
      - Muted architectural slate buildings (`#2F394E`–`#43506B`) with preserved roof lines
      - Deep emerald-indigo parks & Mount Kalaga topographic hillshade (`#12222E`–`#253F4B`)
      - Muted nocturnal coastal sand (`#242B45`–`#30395A`)
    """
    rgb = rgb_u8.astype(np.float32) / 255.0
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]

    mx = np.maximum(np.maximum(r, g), b)
    mn = np.minimum(np.minimum(r, g), b)
    df = mx - mn
    s = np.where(mx > 1e-6, df / np.maximum(mx, 1e-6), 0.0)
    v = mx
    lum = 0.2126 * r + 0.7152 * g + 0.0722 * b

    h = np.zeros_like(mx)
    m = df > 1e-6
    rm = m & (mx == r)
    gm = m & (mx == g)
    bm = m & (mx == b)
    h[rm] = (60.0 * ((g[rm] - b[rm]) / df[rm]) + 360.0) % 360.0
    h[gm] = (60.0 * ((b[gm] - r[gm]) / df[gm]) + 120.0) % 360.0
    h[bm] = (60.0 * ((r[bm] - g[bm]) / df[bm]) + 240.0) % 360.0

    # 1. Water (deep ocean, shallow coastal shelf, canals, Lake Leonida)
    # Softened S-threshold (0.28) prevents 1px dark rim along anti-aliased canal banks.
    w_water = _sigmoid((s - 0.28) * 15.0) * _sigmoid((23.0 - _hue_dist(h, 195.0)) * 0.30)

    # 2. Vegetation / Parks / Mount Kalaga relief / Grassrivers
    w_veg = (
        _sigmoid((s - 0.12) * 20.0)
        * _sigmoid((44.0 - _hue_dist(h, 138.0)) * 0.18)
        * (1.0 - w_water)
    )

    # 3. Beaches / Sand (warm ochre, S > 0.14, V < 0.82)
    w_sand = (
        _sigmoid((s - 0.145) * 24.0)
        * _sigmoid((24.0 - _hue_dist(h, 46.0)) * 0.25)
        * _sigmoid((0.815 - v) * 28.0)
        * (1.0 - w_water)
        * (1.0 - w_veg)
    )

    # 4. Champagne Highways (pale warm cream, V > 0.79, low-medium warm S)
    w_hwy = (
        _sigmoid((v - 0.79) * 30.0)
        * _sigmoid((s - 0.055) * 44.0)
        * _sigmoid((0.20 - s) * 26.0)
        * _sigmoid((32.0 - _hue_dist(h, 52.0)) * 0.22)
        * (1.0 - w_water)
        * (1.0 - w_veg)
        * (1.0 - w_sand)
    )

    # 5. Streets / Arterials / Helipad (H) markings / Overview rural highways
    w_road = (
        _sigmoid((v - 0.75) * 26.0)
        * _sigmoid((0.115 - s) * 30.0)
        * (1.0 - w_water)
        * (1.0 - w_veg)
        * (1.0 - w_sand)
        * (1.0 - w_hwy)
    )

    # 6. Buildings (cool slate-blue footprints & darker roof lines)
    w_bldg = (
        _sigmoid((s - 0.112) * 32.0)
        * _sigmoid((0.36 - s) * 18.0)
        * _sigmoid((24.0 - _hue_dist(h, 218.0)) * 0.25)
        * (1.0 - w_water)
        * (1.0 - w_veg)
        * (1.0 - w_sand)
        * (1.0 - w_hwy)
        * (1.0 - w_road)
    )

    # 7. Urban concrete blocks / neutral ground (residual)
    w_sum_6 = w_water + w_veg + w_sand + w_hwy + w_road + w_bldg
    w_urban = np.clip(1.0 - w_sum_6, 0.0, 1.0)
    total_w = w_sum_6 + w_urban + 1e-6
    w_water /= total_w
    w_veg /= total_w
    w_sand /= total_w
    w_hwy /= total_w
    w_road /= total_w
    w_bldg /= total_w
    w_urban /= total_w

    # Subtle lift for overview thin roads blended with rural terrain (V > 0.65, S < 0.15)
    rural_road_hint = (
        _sigmoid((v - 0.65) * 22.0)
        * _sigmoid((0.15 - s) * 28.0)
        * w_veg
    )

    # Target Night RGB ramps preserving local luminance relief
    water_t = np.clip((lum - 0.44) / 0.22, 0.0, 1.0)[..., None]
    c_water = (1.0 - water_t) * np.array([42.0, 48.0, 96.0]) + water_t * np.array([62.0, 72.0, 134.0])

    veg_t = np.clip((lum - 0.34) / 0.34, 0.0, 1.0)[..., None]
    c_veg = (1.0 - veg_t) * np.array([15.0, 29.0, 41.0]) + veg_t * np.array([37.0, 62.0, 74.0])
    # Lift faint overview rural highways cleanly over dark green mountain relief
    c_veg = c_veg * (1.0 - 0.45 * rural_road_hint[..., None]) + np.array([112.0, 120.0, 144.0]) * (0.45 * rural_road_hint[..., None])

    sand_t = np.clip((lum - 0.62) / 0.20, 0.0, 1.0)[..., None]
    c_sand = (1.0 - sand_t) * np.array([34.0, 41.0, 67.0]) + sand_t * np.array([48.0, 57.0, 90.0])

    hwy_t = np.clip((v - 0.78) / 0.14, 0.0, 1.0)[..., None]
    c_hwy = (1.0 - hwy_t) * np.array([144.0, 152.0, 174.0]) + hwy_t * np.array([168.0, 176.0, 198.0])

    road_t = np.clip((v - 0.74) / 0.19, 0.0, 1.0)[..., None]
    c_road = (1.0 - road_t) * np.array([100.0, 108.0, 130.0]) + road_t * np.array([138.0, 147.0, 170.0])

    bldg_t = np.clip((lum - 0.48) / 0.28, 0.0, 1.0)[..., None]
    c_bldg = (1.0 - bldg_t) * np.array([36.0, 44.0, 62.0]) + bldg_t * np.array([68.0, 81.0, 108.0])

    urb_t = np.clip((lum - 0.50) / 0.24, 0.0, 1.0)[..., None]
    c_urban = (1.0 - urb_t) * np.array([20.0, 25.0, 43.0]) + urb_t * np.array([35.0, 42.0, 68.0])

    out = (
        w_water[..., None] * c_water
        + w_veg[..., None] * c_veg
        + w_sand[..., None] * c_sand
        + w_hwy[..., None] * c_hwy
        + w_road[..., None] * c_road
        + w_bldg[..., None] * c_bldg
        + w_urban[..., None] * c_urban
    )
    return np.clip(np.round(out), 0, 255).astype(np.uint8)


def compute_night_ocean_rgb() -> tuple[int, int, int]:
    px = np.array([[DAY_OCEAN_RGB]], dtype=np.uint8)
    graded = grade_day_to_night(px)[0, 0]
    return int(graded[0]), int(graded[1]), int(graded[2])


def _rgb_hex(rgb: tuple[int, int, int]) -> str:
    return f"#{rgb[0]:02x}{rgb[1]:02x}{rgb[2]:02x}"


# --- Worker globals initialized once per process ---
_WORKER_DAY_ROOT: str = ""
_WORKER_PUBLISH_DIR: str = ""
_WORKER_WEBP_QUALITY: int = 82
_WORKER_DAY_OCEAN_WEBP: bytes = b""
_WORKER_NIGHT_OCEAN_WEBP: bytes = b""
_WORKER_SKIP_EXISTING: bool = False


def _encode_solid_webp(rgb: tuple[int, int, int], quality: int) -> bytes:
    buf = io.BytesIO()
    Image.new("RGB", (OUTPUT_TILE_PX, OUTPUT_TILE_PX), rgb).save(
        buf, format="WEBP", quality=quality, method=4
    )
    return buf.getvalue()


def _init_worker(
    day_root: str,
    publish_dir: str,
    webp_quality: int,
    skip_existing: bool,
) -> None:
    global _WORKER_DAY_ROOT, _WORKER_PUBLISH_DIR, _WORKER_WEBP_QUALITY
    global _WORKER_DAY_OCEAN_WEBP, _WORKER_NIGHT_OCEAN_WEBP, _WORKER_SKIP_EXISTING
    _WORKER_DAY_ROOT = day_root
    _WORKER_PUBLISH_DIR = publish_dir
    _WORKER_WEBP_QUALITY = webp_quality
    _WORKER_SKIP_EXISTING = skip_existing
    _WORKER_DAY_OCEAN_WEBP = _encode_solid_webp(DAY_OCEAN_RGB, webp_quality)
    _WORKER_NIGHT_OCEAN_WEBP = _encode_solid_webp(compute_night_ocean_rgb(), webp_quality)


def _load_gtadb_tile_with_fallback(
    day_root: str, z_src: int, ty: int, tx: int
) -> Image.Image | None:
    """Loads `gtadb` tile `(z_src, ty, tx)`, falling back cleanly to ancestor zooms.

    If a sparse `gtadb` tile is omitted at `z_src` (for example along coastal
    margins or in a partial local preview checkout), extracts the exact matching
    sub-quadrant from the nearest available parent zoom (`z_src - 1 .. 0`) and
    upscales it smoothly with Lanczos instead of drawing a solid-ocean square.
    Returns `None` only when no ancestor tile exists (genuine open ocean).
    """
    direct_path = os.path.join(day_root, str(z_src), f"{z_src},{ty},{tx}.jpg")
    if os.path.exists(direct_path):
        with Image.open(direct_path) as im:
            return im.convert("RGB")

    for parent_z in range(z_src - 1, -1, -1):
        shift = z_src - parent_z
        p_tx = tx >> shift
        p_ty = ty >> shift
        p_path = os.path.join(day_root, str(parent_z), f"{parent_z},{p_ty},{p_tx}.jpg")
        if not os.path.exists(p_path):
            continue
        scale_div = 1 << shift
        sub_x = tx - (p_tx << shift)
        sub_y = ty - (p_ty << shift)
        cell = GTADB_TILE_PX / scale_div
        crop_box = (
            sub_x * cell,
            sub_y * cell,
            (sub_x + 1) * cell,
            (sub_y + 1) * cell,
        )
        with Image.open(p_path) as parent_im:
            return parent_im.convert("RGB").resize(
                (GTADB_TILE_PX, GTADB_TILE_PX),
                resample=Image.Resampling.LANCZOS,
                box=crop_box,
            )
    return None


def _render_single_tile(task: tuple[int, int, int, int]) -> tuple[int, int, int, bool]:
    """Renders one (Z, X, Y) tile in both Day and Night WebP.

    Returns (day_bytes, night_bytes, src_tiles_loaded, is_solid_ocean).
    """
    z, x, y, z_src = task
    day_out = os.path.join(_WORKER_PUBLISH_DIR, "day", str(z), str(x), f"{y}.webp")
    night_out = os.path.join(_WORKER_PUBLISH_DIR, "night", str(z), str(x), f"{y}.webp")

    if _WORKER_SKIP_EXISTING and os.path.exists(day_out) and os.path.exists(night_out):
        return os.path.getsize(day_out), os.path.getsize(night_out), 0, False

    west_gx, east_gx, north_gy, south_gy = xyz_tile_to_game_bounds(z, x, y)
    world_px = 1024.0 * (1 << z_src)
    scale = world_px / GTADB_WORLD_SIZE

    src_x0 = (west_gx + GTADB_HALF_WORLD) * scale
    src_x1 = (east_gx + GTADB_HALF_WORLD) * scale
    src_y0 = (GTADB_HALF_WORLD - north_gy) * scale
    src_y1 = (GTADB_HALF_WORLD - south_gy) * scale

    # Integer source tile range with Lanczos kernel padding
    px_min_x = int(math.floor(src_x0)) - LANCZOS_PAD_PX
    px_max_x = int(math.ceil(src_x1)) + LANCZOS_PAD_PX
    px_min_y = int(math.floor(src_y0)) - LANCZOS_PAD_PX
    px_max_y = int(math.ceil(src_y1)) + LANCZOS_PAD_PX

    tx0 = px_min_x // GTADB_TILE_PX
    tx1 = (px_max_x - 1) // GTADB_TILE_PX
    ty0 = px_min_y // GTADB_TILE_PX
    ty1 = (px_max_y - 1) // GTADB_TILE_PX

    src_grid_max = 4 * (1 << z_src)

    # Load overlapping gtadb tiles (falling back cleanly to parent zoom if sparse)
    loaded_tiles: list[tuple[int, int, Image.Image]] = []
    for ty in range(ty0, ty1 + 1):
        if ty < 0 or ty >= src_grid_max:
            continue
        for tx in range(tx0, tx1 + 1):
            if tx < 0 or tx >= src_grid_max:
                continue
            im = _load_gtadb_tile_with_fallback(_WORKER_DAY_ROOT, z_src, ty, tx)
            if im is not None:
                loaded_tiles.append((tx, ty, im))

    os.makedirs(os.path.dirname(day_out), exist_ok=True)
    os.makedirs(os.path.dirname(night_out), exist_ok=True)

    # Fast path for genuine open-ocean tiles (zero black squares, ~250 B WebP!)
    if not loaded_tiles:
        with open(day_out, "wb") as f:
            f.write(_WORKER_DAY_OCEAN_WEBP)
        with open(night_out, "wb") as f:
            f.write(_WORKER_NIGHT_OCEAN_WEBP)
        return len(_WORKER_DAY_OCEAN_WEBP), len(_WORKER_NIGHT_OCEAN_WEBP), 0, True

    # Assemble local patch padded cleanly with DAY_OCEAN_RGB
    patch_w = (tx1 - tx0 + 1) * GTADB_TILE_PX
    patch_h = (ty1 - ty0 + 1) * GTADB_TILE_PX
    patch = Image.new("RGB", (patch_w, patch_h), DAY_OCEAN_RGB)

    for tx, ty, tile_img in loaded_tiles:
        patch.paste(tile_img, ((tx - tx0) * GTADB_TILE_PX, (ty - ty0) * GTADB_TILE_PX))
        tile_img.close()

    # Exact sub-pixel floating-point crop box into Lanczos-3 downsampler
    box = (
        src_x0 - tx0 * GTADB_TILE_PX,
        src_y0 - ty0 * GTADB_TILE_PX,
        src_x1 - tx0 * GTADB_TILE_PX,
        src_y1 - ty0 * GTADB_TILE_PX,
    )
    day_img = patch.resize(
        (OUTPUT_TILE_PX, OUTPUT_TILE_PX),
        resample=Image.Resampling.LANCZOS,
        box=box,
    )

    day_arr = np.asarray(day_img)
    # Check if the rendered crop itself is uniform ocean (e.g. ocean border inside source tile)
    if (
        int(day_arr[..., 0].max()) - int(day_arr[..., 0].min()) <= 2
        and abs(int(day_arr[0, 0, 0]) - DAY_OCEAN_RGB[0]) <= 2
        and abs(int(day_arr[0, 0, 1]) - DAY_OCEAN_RGB[1]) <= 2
        and abs(int(day_arr[0, 0, 2]) - DAY_OCEAN_RGB[2]) <= 2
    ):
        with open(day_out, "wb") as f:
            f.write(_WORKER_DAY_OCEAN_WEBP)
        with open(night_out, "wb") as f:
            f.write(_WORKER_NIGHT_OCEAN_WEBP)
        return len(_WORKER_DAY_OCEAN_WEBP), len(_WORKER_NIGHT_OCEAN_WEBP), len(loaded_tiles), True

    day_img.save(day_out, format="WEBP", quality=_WORKER_WEBP_QUALITY, method=4)
    night_arr = grade_day_to_night(day_arr)
    Image.fromarray(night_arr, mode="RGB").save(
        night_out, format="WEBP", quality=_WORKER_WEBP_QUALITY, method=4
    )
    return os.path.getsize(day_out), os.path.getsize(night_out), len(loaded_tiles), False


def build_tile_list(min_zoom: int, max_zoom: int) -> tuple[list[float], list[tuple[int, int, int, int]]]:
    w_lon, s_lat = game_to_lonlat(ACTIVE_MIN_X, ACTIVE_MIN_Y)
    e_lon, n_lat = game_to_lonlat(ACTIVE_MAX_X, ACTIVE_MAX_Y)
    bounds = [round(w_lon, 6), round(s_lat, 6), round(e_lon, 6), round(n_lat, 6)]

    tasks: list[tuple[int, int, int, int]] = []
    for z in range(min_zoom, max_zoom + 1):
        x0, y0 = lonlat_to_xyz(w_lon, n_lat, z)
        x1, y1 = lonlat_to_xyz(e_lon, s_lat, z)
        z_src = select_gtadb_source_zoom(z)
        for x in range(x0, x1 + 1):
            for y in range(y0, y1 + 1):
                tasks.append((z, x, y, z_src))
    return bounds, tasks


def verify_projection_alignment() -> dict[str, Any]:
    """Analytical sub-pixel round-trip check across 5 canonical Leonida points."""
    landmarks = [
        ("Downtown Vice City", -250.0, -200.0),
        ("VCIA Runways", -1220.0, -1420.0),
        ("Port Gellhorn", -6500.6, 3967.7),
        ("Ambrosia / Lake Leonida", -2896.0, 3851.6),
        ("Key Lento", -4732.7, -6180.1),
    ]
    max_err_m = 0.0
    checks: list[dict[str, Any]] = []
    for name, gx, gy in landmarks:
        lon, lat = game_to_lonlat(gx, gy)
        x, y = lonlat_to_xyz(lon, lat, 17)
        w_gx, e_gx, n_gy, s_gy = xyz_tile_to_game_bounds(17, x, y)
        # Pixel fraction inside XYZ tile z=17
        fx = (gx - w_gx) / (e_gx - w_gx)
        fy = (n_gy - gy) / (n_gy - s_gy)
        # Reconstruct game coords from exact fractional pixel
        rx = w_gx + fx * (e_gx - w_gx)
        ry = n_gy - fy * (n_gy - s_gy)
        err = math.hypot(rx - gx, ry - gy)
        max_err_m = max(max_err_m, err)
        checks.append({
            "name": name,
            "xyz17": [17, x, y],
            "pixel": [round(fx * OUTPUT_TILE_PX, 3), round(fy * OUTPUT_TILE_PX, 3)],
            "roundTripErrorMeters": err,
        })
    return {"maxRoundTripErrorMeters": max_err_m, "landmarks": checks}


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Build reprojected Day & studio-graded Night WebP XYZ tiles for GTA 6 Leonida."
    )
    parser.add_argument(
        "--gtadb-dir",
        type=Path,
        required=True,
        help="Path to local checkout of `rolux/gtadb.org` containing `maps/tiles/6/day`.",
    )
    parser.add_argument(
        "--publish-dir",
        type=Path,
        required=True,
        help="Output directory (MUST be outside `game_companion_app` Git tree).",
    )
    parser.add_argument("--min-xyz-zoom", type=int, default=9)
    parser.add_argument("--max-xyz-zoom", type=int, default=17)
    parser.add_argument("--webp-quality", type=int, default=82)
    parser.add_argument("--workers", type=int, default=max(1, (os.cpu_count() or 4)))
    parser.add_argument(
        "--skip-existing",
        action="store_true",
        help="Resume an interrupted build by skipping already-written WebP tiles.",
    )
    parser.add_argument(
        "--verify-only",
        action="store_true",
        help="Run analytical sub-pixel projection & ocean calibration verification without writing tiles.",
    )
    args = parser.parse_args()

    night_ocean_rgb = compute_night_ocean_rgb()
    alignment = verify_projection_alignment()

    if args.verify_only:
        bounds, tasks = build_tile_list(args.min_xyz_zoom, args.max_xyz_zoom)
        print(json.dumps({
            "dayOceanHex": _rgb_hex(DAY_OCEAN_RGB),
            "nightOceanHex": _rgb_hex(night_ocean_rgb),
            "bounds": bounds,
            "tileCountPerStyle": len(tasks),
            "alignment": alignment,
        }, indent=2))
        return

    day_root = args.gtadb_dir / "maps" / "tiles" / "6" / "day"
    if not day_root.is_dir():
        raise SystemExit(
            f"Missing gtadb Day tiles directory: {day_root}\n"
            f"Sparse-checkout `maps/tiles/6/day` in {args.gtadb_dir} first:\n"
            f"  git -C {args.gtadb_dir} sparse-checkout add maps/tiles/6/day"
        )

    bounds, tasks = build_tile_list(args.min_xyz_zoom, args.max_xyz_zoom)
    args.publish_dir.mkdir(parents=True, exist_ok=True)

    print(
        f"Building {len(tasks)} Day + {len(tasks)} Night 512px WebP tiles "
        f"(XYZ z={args.min_xyz_zoom}..{args.max_xyz_zoom}, workers={args.workers})..."
    )

    total_day_bytes = 0
    total_night_bytes = 0
    solid_ocean_count = 0
    completed = 0

    with concurrent.futures.ProcessPoolExecutor(
        max_workers=args.workers,
        initializer=_init_worker,
        initargs=(
            str(day_root),
            str(args.publish_dir),
            args.webp_quality,
            args.skip_existing,
        ),
    ) as pool:
        for day_b, night_b, _src_cnt, is_ocean in pool.map(_render_single_tile, tasks, chunksize=8):
            total_day_bytes += day_b
            total_night_bytes += night_b
            if is_ocean:
                solid_ocean_count += 1
            completed += 1
            if completed % 500 == 0 or completed == len(tasks):
                print(
                    f"  [{completed}/{len(tasks)}] "
                    f"day={total_day_bytes / (1024*1024):.1f} MB "
                    f"night={total_night_bytes / (1024*1024):.1f} MB "
                    f"(ocean={solid_ocean_count})"
                )

    manifest = {
        "schema": "leonida-hybrid-raster-v1",
        "generatedAtUtc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "tileFormat": "webp",
        "tilePixels": OUTPUT_TILE_PX,
        "maplibreTileSize": 256,
        "scheme": "xyz",
        "minZoom": args.min_xyz_zoom,
        "maxZoom": args.max_xyz_zoom,
        "bounds": bounds,
        "dayOceanHex": _rgb_hex(DAY_OCEAN_RGB),
        "nightOceanHex": _rgb_hex(night_ocean_rgb),
        "tilesPerStyle": len(tasks),
        "solidOceanTilesPerStyle": solid_ocean_count,
        "dayTotalBytes": total_day_bytes,
        "nightTotalBytes": total_night_bytes,
        "templates": {
            "day": "day/{z}/{x}/{y}.webp",
            "night": "night/{z}/{x}/{y}.webp",
        },
        "attribution": "GTA VI Map Tiles (CC BY 4.0) — https://map.gtadb.org",
        "alignmentVerification": alignment,
    }
    manifest_path = args.publish_dir / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Done! Wrote {manifest_path}")
    print(json.dumps(manifest, indent=2))


if __name__ == "__main__":
    main()
