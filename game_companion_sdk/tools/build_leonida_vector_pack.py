#!/usr/bin/env python3
"""Build the real full-island GTA 6 / Leonida GPU vector pack (CC BY 4.0).

Fuses two open CC BY 4.0 community datasets into three zero-GC split GeoJSON
sources projected onto our exact equatorial inverse Web Mercator bridge:
  1. `fbritoferreira/gta6` (CC BY 4.0):
       - `land.json`    (762 landmass polygons + 1,354 interior water holes)
       - `surface.json` (2,634 real buildings, 242 beaches, 217 urban zones,
                         216 parks, 183 shallow coastal shelves, 4 VCIA runways)
       - `roads.json`   (6,337 roads: highway, main, street, minor)
       - `rails.json`   (304 railway lines)
       - `places.json`  (interior/service venues for conservative enterable tagging)
  2. `rolux/gtadb.org` (CC BY 4.0):
       - `leonida/data/buildings.json`    (98 real 3D landmark meshes)
       - `leonida/data/place_labels.json` (245 calibrated place labels)

Outputs:
  - Bundled offline/local-preview split gzip assets in `--assets-dir`:
      * leonida_base.geojson.gz
      * leonida_buildings.geojson.gz
      * leonida_labels.geojson.gz
  - Optional CDN publishing directory (`--publish-dir`, e.g.
    `../gta6-map-tiles/vector`) containing uncompressed `.geojson` files and
    `manifest.json` (SHA-256 hashes, bounds, CC BY 4.0 attribution) for GitHub
    Pages hosting with full `Access-Control-Allow-Origin: *` CORS support.

Usage:
  python3 tools/build_leonida_vector_pack.py \
    --open-gta6-dir /tmp/open-gta6-inspect \
    --gtadb-dir /tmp/gtadb-inspect \
    --assets-dir assets/data \
    [--publish-dir ../gta6-map-tiles/vector]
"""

from __future__ import annotations

import argparse
import gzip
import hashlib
import json
import math
import os
from collections import Counter, defaultdict
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Sequence, Tuple

# Exact mirror of GameCoordinateProjection.gta6 (lib/sdk/map/game_coordinate_projection.dart)
EARTH_RADIUS_M = 6378137.0
METERS_PER_DEG = EARTH_RADIUS_M * math.pi / 180.0
ORIGIN_GAME_X = -3456.0
ORIGIN_GAME_Y = 960.0

# Curated interior/enterable venue service labels from open-gta6 places.json.
ENTERABLE_SERVICE_TOKENS = {
    "safehouse",
    "gun shop",
    "mod shop",
    "clothes shop",
    "hair salon",
    "nightclub",
    "strip club",
    "bar",
    "supermarket",
    "electronics shop",
    "fence",
    "hotel",
    "food",
    "police station",
    "marina",
    "hospital",
    "fire station",
    "cinema",
    "arcade",
    "bank",
    "pawn",
}
ENTERABLE_KINDS = {"safehouse", "fence", "hotel", "food"}


def map_units_to_game(mx: float, my: float) -> Tuple[float, float]:
    """Convert fbritoferreira/gta6 1024-unit grid to GTA 6 meter coords."""
    return (mx * 32.0 - 16384.0, 16384.0 - my * 32.0)


def game_to_lonlat(gx: float, gy: float) -> Tuple[float, float]:
    """Exact equatorial inverse Web Mercator projection matching Dart SDK."""
    lon = (gx - ORIGIN_GAME_X) / METERS_PER_DEG
    lat_rad = 2.0 * math.atan(math.exp((gy - ORIGIN_GAME_Y) / EARTH_RADIUS_M)) - (
        math.pi / 2.0
    )
    lat = lat_rad * (180.0 / math.pi)
    return (round(lon, 6), round(lat, 6))


def signed_area(ring: Sequence[Tuple[float, float]]) -> float:
    """Shoelace signed area. Positive => CCW in Cartesian / (lon, lat)."""
    if len(ring) < 3:
        return 0.0
    total = 0.0
    for i in range(len(ring) - 1):
        x0, y0 = ring[i]
        x1, y1 = ring[i + 1]
        total += x0 * y1 - x1 * y0
    return 0.5 * total


def douglas_peucker(
    pts: Sequence[Tuple[float, float]], tol: float
) -> List[Tuple[float, float]]:
    """Iterative Douglas-Peucker polyline simplification in coordinate units."""
    if len(pts) <= 2 or tol <= 0.0:
        return list(pts)
    tol2 = tol * tol
    keep = [False] * len(pts)
    keep[0] = True
    keep[-1] = True
    stack = [(0, len(pts) - 1)]
    while stack:
        a, b = stack.pop()
        ax, ay = pts[a]
        bx, by = pts[b]
        dx = bx - ax
        dy = by - ay
        d2 = dx * dx + dy * dy
        max_d2 = -1.0
        idx = -1
        for i in range(a + 1, b):
            px, py = pts[i]
            if d2 == 0.0:
                dist2 = (px - ax) ** 2 + (py - ay) ** 2
            else:
                t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / d2))
                qx = ax + t * dx
                qy = ay + t * dy
                dist2 = (px - qx) ** 2 + (py - qy) ** 2
            if dist2 > max_d2:
                max_d2 = dist2
                idx = i
        if max_d2 > tol2 and idx != -1:
            keep[idx] = True
            stack.append((a, idx))
            stack.append((idx, b))
    return [pts[i] for i, k in enumerate(keep) if k]


def clean_ring_game_to_lonlat(
    game_pts: Sequence[Tuple[float, float]],
    *,
    simplify_m: float = 0.0,
    ccw: bool = True,
) -> Optional[List[List[float]]]:
    """Simplify, project, close, deduplicate, and enforce RFC 7946 winding."""
    pts = list(game_pts)
    if len(pts) < 3:
        return None
    if pts[0] != pts[-1]:
        pts.append(pts[0])
    if simplify_m > 0.0 and len(pts) > 5:
        # Preserve closed loop by simplifying open ring + re-closing.
        open_pts = douglas_peucker(pts[:-1], simplify_m)
        if len(open_pts) < 3:
            open_pts = pts[:-1]
        pts = open_pts + [open_pts[0]]

    projected: List[Tuple[float, float]] = []
    for gx, gy in pts:
        ll = game_to_lonlat(gx, gy)
        if not projected or projected[-1] != ll:
            projected.append(ll)
    if len(projected) < 3:
        return None
    if projected[0] != projected[-1]:
        projected.append(projected[0])
    if len(projected) < 4:
        return None

    area = signed_area(projected)
    if abs(area) < 1e-13:
        return None
    # RFC 7946: exterior rings CCW (area > 0), interior holes CW (area < 0).
    if ccw and area < 0:
        projected.reverse()
    elif (not ccw) and area > 0:
        projected.reverse()

    return [[p[0], p[1]] for p in projected]


def clean_line_game_to_lonlat(
    game_pts: Sequence[Tuple[float, float]], *, simplify_m: float = 0.0
) -> Optional[List[List[float]]]:
    pts = douglas_peucker(game_pts, simplify_m) if simplify_m > 0.0 else list(game_pts)
    projected: List[Tuple[float, float]] = []
    for gx, gy in pts:
        ll = game_to_lonlat(gx, gy)
        if not projected or projected[-1] != ll:
            projected.append(ll)
    if len(projected) < 2:
        return None
    return [[p[0], p[1]] for p in projected]


def point_in_ring(px: float, py: float, ring: Sequence[Tuple[float, float]]) -> bool:
    """Ray-casting point-in-polygon test in game meter space."""
    inside = False
    n = len(ring)
    j = n - 1
    for i in range(n):
        xi, yi = ring[i]
        xj, yj = ring[j]
        if ((yi > py) != (yj > py)) and (
            px < (xj - xi) * (py - yi) / ((yj - yi) or 1e-12) + xi
        ):
            inside = not inside
        j = i
    return inside


def point_to_ring_distance(
    px: float, py: float, ring: Sequence[Tuple[float, float]]
) -> float:
    best2 = float("inf")
    for i in range(len(ring) - 1):
        ax, ay = ring[i]
        bx, by = ring[i + 1]
        dx = bx - ax
        dy = by - ay
        d2 = dx * dx + dy * dy
        if d2 == 0.0:
            dist2 = (px - ax) ** 2 + (py - ay) ** 2
        else:
            t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / d2))
            qx = ax + t * dx
            qy = ay + t * dy
            dist2 = (px - qx) ** 2 + (py - qy) ** 2
        if dist2 < best2:
            best2 = dist2
    return math.sqrt(best2)


# ---------------------------------------------------------------------------
# True Non-Convex Multi-Tier Architectural Silhouette Extractor for 3D Meshes
# ---------------------------------------------------------------------------


def _rasterize_triangle_to_grid(
    x0: float,
    y0: float,
    x1: float,
    y1: float,
    x2: float,
    y2: float,
    min_x: float,
    min_y: float,
    cell: float,
    nx: int,
    ny: int,
    occ: bytearray,
) -> None:
    """Mark all grid cells covered by 2D triangle (including thin edges)."""
    tx0 = min(x0, x1, x2)
    tx1 = max(x0, x1, x2)
    ty0 = min(y0, y1, y2)
    ty1 = max(y0, y1, y2)

    ix0 = max(0, int(math.floor((tx0 - min_x) / cell)))
    ix1 = min(nx - 1, int(math.floor((tx1 - min_x) / cell)))
    iy0 = max(0, int(math.floor((ty0 - min_y) / cell)))
    iy1 = min(ny - 1, int(math.floor((ty1 - min_y) / cell)))

    # Mark vertex cells so very slender elements (masts/spires) never vanish.
    for vx, vy in ((x0, y0), (x1, y1), (x2, y2)):
        cx = max(0, min(nx - 1, int(math.floor((vx - min_x) / cell))))
        cy = max(0, min(ny - 1, int(math.floor((vy - min_y) / cell))))
        occ[cy * nx + cx] = 1

    # Edge sampling for skinny vertical wall triangles (degenerate in XY).
    for (ax, ay), (bx, by) in (((x0, y0), (x1, y1)), ((x1, y1), (x2, y2)), ((x2, y2), (x0, y0))):
        dist = math.hypot(bx - ax, by - ay)
        steps = max(1, int(math.ceil(dist / (cell * 0.5))))
        for s in range(1, steps):
            t = s / steps
            cx = max(0, min(nx - 1, int(math.floor((ax + t * (bx - ax) - min_x) / cell))))
            cy = max(0, min(ny - 1, int(math.floor((ay + t * (by - ay) - min_y) / cell))))
            occ[cy * nx + cx] = 1

    denom = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
    if abs(denom) < 1e-6:
        return
    inv_d = 1.0 / denom
    for iy in range(iy0, iy1 + 1):
        py = min_y + (iy + 0.5) * cell
        row_off = iy * nx
        for ix in range(ix0, ix1 + 1):
            if occ[row_off + ix]:
                continue
            px = min_x + (ix + 0.5) * cell
            a = ((y1 - y2) * (px - x2) + (x2 - x1) * (py - y2)) * inv_d
            b = ((y2 - y0) * (px - x2) + (x0 - x2) * (py - y2)) * inv_d
            c = 1.0 - a - b
            if a >= -0.02 and b >= -0.02 and c >= -0.02:
                occ[row_off + ix] = 1


def _trace_grid_contours(
    occ: bytearray, nx: int, ny: int, min_x: float, min_y: float, cell: float
) -> List[List[Tuple[float, float]]]:
    """Trace exact CCW outer boundary polygons of occupied grid cells.

    Handles L-shaped, U-shaped, courtyard, and multi-tower footprints faithfully
    without convex-hull bloat.
    """
    # Directed boundary segments with occupied cell on the LEFT (CCW exterior).
    adj: Dict[Tuple[int, int], List[Tuple[int, int]]] = defaultdict(list)
    for iy in range(ny):
        row = iy * nx
        for ix in range(nx):
            if not occ[row + ix]:
                continue
            # Bottom edge (iy-1 empty): left -> right
            if iy == 0 or not occ[(iy - 1) * nx + ix]:
                adj[(ix, iy)].append((ix + 1, iy))
            # Right edge (ix+1 empty): bottom -> top
            if ix == nx - 1 or not occ[row + ix + 1]:
                adj[(ix + 1, iy)].append((ix + 1, iy + 1))
            # Top edge (iy+1 empty): right -> left
            if iy == ny - 1 or not occ[(iy + 1) * nx + ix]:
                adj[(ix + 1, iy + 1)].append((ix, iy + 1))
            # Left edge (ix-1 empty): top -> bottom
            if ix == 0 or not occ[row + ix - 1]:
                adj[(ix, iy + 1)].append((ix, iy))

    used: set[Tuple[Tuple[int, int], Tuple[int, int]]] = set()
    loops: List[List[Tuple[float, float]]] = []

    def _turn_score(
        prev: Tuple[int, int], curr: Tuple[int, int], nxt: Tuple[int, int]
    ) -> int:
        # Prefer right-most turn on saddle vertices so touching corners split cleanly.
        dx1, dy1 = curr[0] - prev[0], curr[1] - prev[1]
        dx2, dy2 = nxt[0] - curr[0], nxt[1] - curr[1]
        cross = dx1 * dy2 - dy1 * dx2
        dot = dx1 * dx2 + dy1 * dy2
        if cross < 0:
            return 0  # right turn
        if cross == 0 and dot > 0:
            return 1  # straight
        return 2  # left turn

    for start, outs in list(adj.items()):
        for nxt0 in outs:
            if (start, nxt0) in used:
                continue
            loop_pts: List[Tuple[int, int]] = [start]
            prev, curr = start, nxt0
            used.add((prev, curr))
            guard = 0
            while curr != start and guard < 100000:
                guard += 1
                loop_pts.append(curr)
                cands = [n for n in adj.get(curr, ()) if (curr, n) not in used]
                if not cands:
                    break
                if len(cands) == 1:
                    nxt = cands[0]
                else:
                    cands.sort(key=lambda n: _turn_score(prev, curr, n))
                    nxt = cands[0]
                used.add((curr, nxt))
                prev, curr = curr, nxt
            if curr == start and len(loop_pts) >= 4:
                # Collapse collinear grid steps first, then convert to game meters.
                corners: List[Tuple[float, float]] = []
                m = len(loop_pts)
                for i in range(m):
                    p_prev = loop_pts[(i - 1) % m]
                    p_curr = loop_pts[i]
                    p_next = loop_pts[(i + 1) % m]
                    if (p_curr[0] - p_prev[0]) * (p_next[1] - p_curr[1]) != (
                        p_curr[1] - p_prev[1]
                    ) * (p_next[0] - p_curr[0]):
                        corners.append(
                            (min_x + p_curr[0] * cell, min_y + p_curr[1] * cell)
                        )
                if len(corners) >= 3:
                    corners.append(corners[0])
                    # Keep exterior CCW contours (positive area) above 4 m^2 so
                    # monuments and narrow radio mast tiers are preserved cleanly.
                    if signed_area(corners) >= 4.0:
                        loops.append(corners)

    return loops


def extract_mesh_tiers(
    mesh_id: str,
    mesh_name: str,
    verts: Sequence[float],
    indices: Sequence[int],
) -> List[Dict[str, object]]:
    """Extract true non-convex stepped 3D footprint tiers from a gtadb mesh."""
    n_verts = len(verts) // 3
    if n_verts < 3 or len(indices) < 3:
        return []

    xs = verts[0::3]
    ys = verts[1::3]
    zs = verts[2::3]
    min_x, max_x = min(xs), max(xs)
    min_y, max_y = min(ys), max(ys)
    min_z, max_z = min(zs), max(zs)
    total_h = max_z - min_z
    if total_h < 3.0:
        return []

    # Collect triangles with their XY coords and Z range, plus horizontal roof heights.
    tris: List[Tuple[float, float, float, float, float, float, float, float]] = []
    roof_weights: Dict[int, float] = defaultdict(float)

    for i in range(0, len(indices) - 2, 3):
        i0, i1, i2 = indices[i], indices[i + 1], indices[i + 2]
        if i0 >= n_verts or i1 >= n_verts or i2 >= n_verts:
            continue
        x0, y0, z0 = verts[i0 * 3], verts[i0 * 3 + 1], verts[i0 * 3 + 2] - min_z
        x1, y1, z1 = verts[i1 * 3], verts[i1 * 3 + 1], verts[i1 * 3 + 2] - min_z
        x2, y2, z2 = verts[i2 * 3], verts[i2 * 3 + 1], verts[i2 * 3 + 2] - min_z
        tz_lo = min(z0, z1, z2)
        tz_hi = max(z0, z1, z2)
        tris.append((x0, y0, x1, y1, x2, y2, tz_lo, tz_hi))

        # Horizontal slab/roof detection via cross-product normal Z.
        ux, uy, uz = x1 - x0, y1 - y0, z1 - z0
        vx, vy, vz = x2 - x0, y2 - y0, z2 - z0
        nx_v = uy * vz - uz * vy
        ny_v = uz * vx - ux * vz
        nz_v = ux * vy - uy * vx
        n_len = math.sqrt(nx_v * nx_v + ny_v * ny_v + nz_v * nz_v)
        if n_len > 1e-4 and abs(nz_v) / n_len > 0.72:
            avg_z = (z0 + z1 + z2) / 3.0
            if avg_z >= 4.0:
                bucket = int(round(avg_z / 5.0) * 5)
                roof_weights[bucket] += 0.5 * abs(nz_v)

    # Choose up to 4 clean architectural height cutoffs (non-overlapping bands).
    span_xy = max(max_x - min_x, max_y - min_y)
    is_slender_mast = (total_h > 80.0 and span_xy < 38.0) or (
        "mast" in mesh_name.lower() or "antenna" in mesh_name.lower()
    )

    cutoffs: List[float] = []
    if is_slender_mast:
        cutoffs = [
            round(total_h * 0.25, 1),
            round(total_h * 0.55, 1),
            round(total_h * 0.80, 1),
            round(total_h, 1),
        ]
    else:
        # Pick top distinct roof terrace elevations separated by >= max(10m, 14% height).
        min_sep = max(10.0, total_h * 0.14)
        ranked_roofs = sorted(roof_weights.items(), key=lambda kv: kv[1], reverse=True)
        selected: List[float] = []
        for h_bucket, weight in ranked_roofs:
            h_val = min(float(h_bucket), total_h)
            if h_val < 5.0 or (total_h - h_val) < min_sep * 0.65:
                continue
            if all(abs(h_val - s) >= min_sep for s in selected):
                selected.append(h_val)
            if len(selected) >= 3:
                break
        selected.sort()
        selected.append(round(total_h, 1))
        cutoffs = selected

    # Adaptive grid cell size: crisp ~1.8m-3.0m for towers, ~0.8m for narrow masts.
    cell = max(0.8, min(3.0, span_xy / 52.0))
    pad = cell * 2.0
    g_min_x = min_x - pad
    g_min_y = min_y - pad
    nx = max(6, int(math.ceil((max_x - min_x + 2 * pad) / cell)))
    ny = max(6, int(math.ceil((max_y - min_y + 2 * pad) / cell)))

    out_tiers: List[Dict[str, object]] = []
    prev_h = 0.0
    for t_idx, top_h in enumerate(cutoffs):
        if top_h - prev_h < 2.0:
            continue
        occ = bytearray(nx * ny)
        # Include triangles that exist within or above this tier's mid-band.
        slice_z = prev_h + min(2.0, (top_h - prev_h) * 0.35)
        for x0, y0, x1, y1, x2, y2, tz_lo, tz_hi in tris:
            if tz_hi >= slice_z and tz_lo <= top_h + 1.0:
                _rasterize_triangle_to_grid(
                    x0, y0, x1, y1, x2, y2, g_min_x, g_min_y, cell, nx, ny, occ
                )

        contours = _trace_grid_contours(occ, nx, ny, g_min_x, g_min_y, cell)
        if not contours:
            continue

        is_crown = (len(cutoffs) >= 2) and (t_idx == len(cutoffs) - 1) and (top_h >= 45.0)
        tier_label = "crown" if is_crown else ("shaft" if t_idx > 0 else "base")
        for c_idx, ring in enumerate(contours):
            # Simplify stair-stepped grid corners cleanly back into crisp straight walls.
            simp_ring = douglas_peucker(ring[:-1], cell * 1.15)
            if len(simp_ring) < 3:
                simp_ring = ring[:-1]
            simp_ring.append(simp_ring[0])
            area_m2 = abs(signed_area(simp_ring))
            if area_m2 < 4.0:
                continue
            out_tiers.append(
                {
                    "id": f"gtadb_{mesh_id}_t{t_idx}_{c_idx}",
                    "landmark_id": mesh_id,
                    "name": mesh_name,
                    "ring_game": simp_ring,
                    "area_m2": area_m2,
                    "min_height": round(prev_h, 1),
                    "height": round(top_h, 1),
                    "building_type": "mast"
                    if is_slender_mast
                    else ("crown" if is_crown else "skyscraper"),
                    "tier": tier_label,
                    "is_landmark": True,
                }
            )
        prev_h = top_h

    return out_tiers


def estimate_surface_building_height(
    cx: float, cy: float, area_m2: float, idx: int
) -> float:
    """Deterministic region- & area-calibrated height (meters) for real footprints."""
    # Stable deterministic variation [0.85 .. 1.20] so skyline looks organic, not flat.
    jitter = 0.85 + (((idx * 2654435761) & 0xFFFF) / 65535.0) * 0.35

    # Downtown Vice / Tequesta / Bayside skyline core
    if -1150.0 <= cx <= 350.0 and -1500.0 <= cy <= 1400.0:
        if area_m2 >= 3000.0:
            base = 62.0
        elif area_m2 >= 1200.0:
            base = 42.0
        elif area_m2 >= 450.0:
            base = 24.0
        else:
            base = 14.0
    # Vice Beach high-rise & Art Deco strip
    elif 850.0 <= cx <= 2200.0 and -1400.0 <= cy <= 2800.0:
        if area_m2 >= 2400.0:
            base = 54.0
        elif area_m2 >= 900.0:
            base = 34.0
        elif area_m2 >= 350.0:
            base = 18.0
        else:
            base = 11.0
    # Port Gellhorn / Ambrosia / VCIA commercial & industrial districts
    elif -8500.0 <= cx <= -1400.0 and -1800.0 <= cy <= 5800.0:
        if area_m2 >= 3500.0:
            base = 24.0
        elif area_m2 >= 900.0:
            base = 16.0
        else:
            base = 10.0
    # Grassrivers, Hamlet, Leonida Keys, Mount Kalaga (low-rise coastal/rural)
    else:
        if area_m2 >= 2000.0:
            base = 16.0
        elif area_m2 >= 500.0:
            base = 11.0
        else:
            base = 7.5

    return round(max(6.0, min(95.0, base * jitter)), 1)


def is_enterable_place(place: Dict[str, object]) -> Optional[str]:
    """Return normalized venue label if place represents an interior/service building."""
    service = str(place.get("service") or "").strip()
    kind = str(place.get("kind") or "").strip().lower()
    if service:
        parts = [p.strip() for p in service.split(",") if p.strip()]
        for part in parts:
            low = part.lower()
            if low in ENTERABLE_SERVICE_TOKENS:
                return part
    if kind in ENTERABLE_KINDS:
        return kind.title()
    return None


def build_pack(
    open_gta6_dir: Path,
    gtadb_dir: Path,
    assets_dir: Path,
    publish_dir: Optional[Path] = None,
) -> Dict[str, object]:
    # -----------------------------------------------------------------------
    # 1. BASE LAYER (`leonida_base.geojson`)
    # -----------------------------------------------------------------------
    base_features: List[Dict[str, object]] = []

    with open(open_gta6_dir / "public/data/land.json", "r", encoding="utf-8") as f:
        land_polys = json.load(f)

    land_count = 0
    hole_count = 0
    land_rings_game: List[List[Tuple[float, float]]] = []
    for idx, poly in enumerate(land_polys):
        if not poly:
            continue
        outer_game = [map_units_to_game(pt[0], pt[1]) for pt in poly[0]]
        outer_ll = clean_ring_game_to_lonlat(outer_game, simplify_m=2.5, ccw=True)
        if outer_ll is None:
            continue
        rings_ll = [outer_ll]
        land_rings_game.append(outer_game)
        for hole in poly[1:]:
            hole_game = [map_units_to_game(pt[0], pt[1]) for pt in hole]
            hole_ll = clean_ring_game_to_lonlat(hole_game, simplify_m=2.5, ccw=False)
            if hole_ll is not None:
                rings_ll.append(hole_ll)
                hole_count += 1
        base_features.append(
            {
                "type": "Feature",
                "id": f"land_{idx}",
                "properties": {"class": "land"},
                "geometry": {"type": "Polygon", "coordinates": rings_ll},
            }
        )
        land_count += 1

    with open(open_gta6_dir / "public/data/surface.json", "r", encoding="utf-8") as f:
        surface_fc = json.load(f)

    surface_counts: Counter[str] = Counter()
    raw_surface_buildings: List[Dict[str, object]] = []
    paved_boxes_game: List[Tuple[float, float, float, float]] = []

    for idx, feat in enumerate(surface_fc["features"]):
        layer = feat["properties"].get("layer")
        coords = feat["geometry"]["coordinates"]
        if not coords:
            continue
        outer_game = [map_units_to_game(pt[0], pt[1]) for pt in coords[0]]
        if outer_game[0] != outer_game[-1]:
            outer_game.append(outer_game[0])

        if layer == "building":
            area_m2 = abs(signed_area(outer_game))
            if area_m2 < 12.0:
                continue
            gxs = [p[0] for p in outer_game]
            gys = [p[1] for p in outer_game]
            raw_surface_buildings.append(
                {
                    "id": f"surf_bldg_{idx}",
                    "ring_game": outer_game,
                    "holes_game": [
                        [map_units_to_game(pt[0], pt[1]) for pt in h]
                        for h in coords[1:]
                    ],
                    "area_m2": area_m2,
                    "bbox": (min(gxs), min(gys), max(gxs), max(gys)),
                    "cx": (min(gxs) + max(gxs)) * 0.5,
                    "cy": (min(gys) + max(gys)) * 0.5,
                }
            )
            continue

        if layer in ("shallow", "sand", "urban", "park", "paved"):
            outer_ll = clean_ring_game_to_lonlat(outer_game, simplify_m=1.2, ccw=True)
            if outer_ll is None:
                continue
            rings_ll = [outer_ll]
            for h in coords[1:]:
                h_game = [map_units_to_game(pt[0], pt[1]) for pt in h]
                h_ll = clean_ring_game_to_lonlat(h_game, simplify_m=1.2, ccw=False)
                if h_ll is not None:
                    rings_ll.append(h_ll)
            if layer == "paved":
                gxs = [p[0] for p in outer_game]
                gys = [p[1] for p in outer_game]
                paved_boxes_game.append((min(gxs), min(gys), max(gxs), max(gys)))
            base_features.append(
                {
                    "type": "Feature",
                    "id": f"{layer}_{idx}",
                    "properties": {"class": layer},
                    "geometry": {"type": "Polygon", "coordinates": rings_ll},
                }
            )
            surface_counts[layer] += 1

    # Railways (304 polylines)
    with open(open_gta6_dir / "public/data/rails.json", "r", encoding="utf-8") as f:
        rails_fc = json.load(f)
    rail_count = 0
    for idx, feat in enumerate(rails_fc["features"]):
        pts_game = [map_units_to_game(pt[0], pt[1]) for pt in feat["geometry"]["coordinates"]]
        line_ll = clean_line_game_to_lonlat(pts_game, simplify_m=1.5)
        if line_ll is not None:
            base_features.append(
                {
                    "type": "Feature",
                    "id": f"rail_{idx}",
                    "properties": {"class": "rail"},
                    "geometry": {"type": "LineString", "coordinates": line_ll},
                }
            )
            rail_count += 1

    # Roads (6,337 polylines simplified cleanly at 1.5m)
    with open(open_gta6_dir / "public/data/roads.json", "r", encoding="utf-8") as f:
        roads_fc = json.load(f)
    road_counts: Counter[str] = Counter()
    for idx, feat in enumerate(roads_fc["features"]):
        kind = feat["properties"].get("kind", "street")
        pts_game = [map_units_to_game(pt[0], pt[1]) for pt in feat["geometry"]["coordinates"]]
        tol = 2.5 if kind == "minor" else 1.5
        line_ll = clean_line_game_to_lonlat(pts_game, simplify_m=tol)
        if line_ll is not None:
            base_features.append(
                {
                    "type": "Feature",
                    "id": f"road_{idx}",
                    "properties": {"class": "road", "road_type": kind},
                    "geometry": {"type": "LineString", "coordinates": line_ll},
                }
            )
            road_counts[kind] += 1

    # -----------------------------------------------------------------------
    # 2. BUILDINGS LAYER (`leonida_buildings.geojson`)
    #    Fuses gtadb.org's 98 true 3D multi-tier landmark silhouettes with
    #    surface.json's 2,634 real footprints + conservative enterable tagging.
    # -----------------------------------------------------------------------
    with open(gtadb_dir / "leonida/data/buildings.json", "r", encoding="utf-8") as f:
        gtadb_buildings = json.load(f)

    landmark_tiers: List[Dict[str, object]] = []
    landmark_base_boxes: List[Tuple[float, float, float, float, List[Tuple[float, float]]]] = []
    meshes_extracted = 0

    for mesh in gtadb_buildings["meshes"]:
        mesh_id, mesh_name, verts, indices = mesh[0], mesh[1], mesh[2], mesh[3]
        tiers = extract_mesh_tiers(mesh_id, mesh_name, verts, indices)
        if not tiers:
            continue
        meshes_extracted += 1
        for t in tiers:
            ring = t["ring_game"]
            gxs = [p[0] for p in ring]
            gys = [p[1] for p in ring]
            t["bbox"] = (min(gxs), min(gys), max(gxs), max(gys))
            t["cx"] = (min(gxs) + max(gxs)) * 0.5
            t["cy"] = (min(gys) + max(gys)) * 0.5
            landmark_tiers.append(t)
            if t["min_height"] == 0.0:
                landmark_base_boxes.append(
                    (min(gxs), min(gys), max(gxs), max(gys), ring)
                )

    # Filter out surface.json footprints superseded by a gtadb 3D landmark base
    # to eliminate any 3D z-fighting on identical tower sites.
    kept_surface_buildings: List[Dict[str, object]] = []
    superseded_count = 0
    for sb in raw_surface_buildings:
        cx, cy = sb["cx"], sb["cy"]
        bx0, by0, bx1, by1 = sb["bbox"]
        superseded = False
        for lx0, ly0, lx1, ly1, lring in landmark_base_boxes:
            if bx1 < lx0 or bx0 > lx1 or by1 < ly0 or by0 > ly1:
                continue
            if point_in_ring(cx, cy, lring):
                superseded = True
                break
        if superseded:
            superseded_count += 1
            continue
        kept_surface_buildings.append(sb)

    # Combine candidate building records for conservative enterable tagging.
    # Each logical building group has a group_id so multi-tier enterables stay uniform.
    building_records: List[Dict[str, object]] = []
    for t in landmark_tiers:
        building_records.append(
            {
                "id": t["id"],
                "group_id": f"gtadb_{t['landmark_id']}",
                "name": t["name"],
                "ring_game": t["ring_game"],
                "holes_game": [],
                "area_m2": t["area_m2"],
                "bbox": t["bbox"],
                "cx": t["cx"],
                "cy": t["cy"],
                "min_height": t["min_height"],
                "height": t["height"],
                "building_type": t["building_type"],
                "is_landmark": True,
                "enterable": False,
                "venue_type": None,
            }
        )

    for idx, sb in enumerate(kept_surface_buildings):
        h = estimate_surface_building_height(sb["cx"], sb["cy"], sb["area_m2"], idx)
        building_records.append(
            {
                "id": sb["id"],
                "group_id": sb["id"],
                "name": None,
                "ring_game": sb["ring_game"],
                "holes_game": sb["holes_game"],
                "area_m2": sb["area_m2"],
                "bbox": sb["bbox"],
                "cx": sb["cx"],
                "cy": sb["cy"],
                "min_height": 0.0,
                "height": h,
                "building_type": "highrise" if h >= 42.0 else "standard",
                "is_landmark": h >= 65.0,
                "enterable": False,
                "venue_type": None,
            }
        )

    # Conservative enterable tagging from places.json (point-in-polygon first,
    # then tight <=22m fallback excluding oversized footprints > 15,000 m^2).
    with open(open_gta6_dir / "public/data/places.json", "r", encoding="utf-8") as f:
        places = json.load(f)

    # Only match against ground-level footprints (min_height == 0)
    ground_indices = [
        i for i, b in enumerate(building_records) if b["min_height"] == 0.0
    ]
    enterable_groups: Dict[str, Tuple[str, str]] = {}

    for place in places:
        venue_type = is_enterable_place(place)
        if not venue_type:
            continue
        gx, gy = map_units_to_game(place["x"], place["y"])
        # Exclude pins sitting directly on airport runway aprons
        if any(
            x0 <= gx <= x1 and y0 <= gy <= y1
            for (x0, y0, x1, y1) in paved_boxes_game
        ):
            continue

        # Pass A: Exact point-in-polygon (prefer smallest enclosing building <= 25,000 m^2)
        best_idx = -1
        best_area = float("inf")
        for bi in ground_indices:
            b = building_records[bi]
            if b["area_m2"] > 25000.0:
                continue
            x0, y0, x1, y1 = b["bbox"]
            if x0 <= gx <= x1 and y0 <= gy <= y1:
                if point_in_ring(gx, gy, b["ring_game"]) and b["area_m2"] < best_area:
                    best_area = b["area_m2"]
                    best_idx = bi

        # Pass B: Tight edge distance fallback (<= 22 m, area <= 15,000 m^2)
        if best_idx == -1:
            best_dist = 22.0
            for bi in ground_indices:
                b = building_records[bi]
                if b["area_m2"] > 15000.0:
                    continue
                x0, y0, x1, y1 = b["bbox"]
                if gx < x0 - 22.0 or gx > x1 + 22.0 or gy < y0 - 22.0 or gy > y1 + 22.0:
                    continue
                d = point_to_ring_distance(gx, gy, b["ring_game"])
                if d < best_dist:
                    best_dist = d
                    best_idx = bi

        if best_idx != -1:
            grp = str(building_records[best_idx]["group_id"])
            enterable_groups.setdefault(grp, (venue_type, str(place.get("name") or "")))

    # Compute max height per logical building group so tall office towers with a
    # ground-floor café only highlight their ground podium tier as enterable,
    # whereas hotels/safehouses and mid/low-rise venues highlight the full building.
    group_max_height: Dict[str, float] = {}
    for b in building_records:
        grp = str(b["group_id"])
        h = float(b["height"])
        if h > group_max_height.get(grp, 0.0):
            group_max_height[grp] = h

    full_tower_venue_types = {"hotel", "safehouse"}
    building_features: List[Dict[str, object]] = []
    enterable_feature_count = 0
    for b in building_records:
        grp = str(b["group_id"])
        matched_ent = enterable_groups.get(grp)
        if matched_ent is not None:
            v_type = matched_ent[0].lower()
            is_tall_tower = group_max_height.get(grp, 0.0) > 90.0
            is_ent = (
                True
                if (not is_tall_tower or v_type in full_tower_venue_types)
                else (float(b["min_height"]) == 0.0)
            )
        else:
            is_ent = False

        outer_ll = clean_ring_game_to_lonlat(b["ring_game"], simplify_m=0.8, ccw=True)
        if outer_ll is None:
            continue
        rings_ll = [outer_ll]
        for h_game in b["holes_game"]:
            h_ll = clean_ring_game_to_lonlat(h_game, simplify_m=0.8, ccw=False)
            if h_ll is not None:
                rings_ll.append(h_ll)
        props: Dict[str, object] = {
            "class": "building",
            "height": b["height"],
            "min_height": b["min_height"],
            "enterable": is_ent,
            "building_type": b["building_type"],
            "is_landmark": b["is_landmark"],
        }
        # Preserve canonical gtadb landmark name; store enterable venue separately.
        if b["name"]:
            props["name"] = b["name"]
        elif is_ent and matched_ent is not None and matched_ent[1]:
            props["name"] = matched_ent[1]

        if is_ent and matched_ent is not None:
            enterable_feature_count += 1
            props["venue_type"] = matched_ent[0]
            if matched_ent[1]:
                props["venue_name"] = matched_ent[1]

        building_features.append(
            {
                "type": "Feature",
                "id": b["id"],
                "properties": props,
                "geometry": {"type": "Polygon", "coordinates": rings_ll},
            }
        )

    # -----------------------------------------------------------------------
    # 3. CALIBRATED LABELS LAYER (`leonida_labels.geojson`)
    # -----------------------------------------------------------------------
    with open(gtadb_dir / "leonida/data/place_labels.json", "r", encoding="utf-8") as f:
        gtadb_labels = json.load(f)["labels"]

    label_features: List[Dict[str, object]] = []
    label_tier_counts: Counter[str] = Counter()

    overview_municipalities = {
        "Vice City",
        "Vice Beach",
        "Port Gellhorn",
        "Ambrosia",
    }

    for idx, lbl in enumerate(gtadb_labels):
        name = str(lbl.get("name") or "").strip()
        kind = str(lbl.get("kind") or "").strip().lower()
        pt = lbl.get("point")
        min_z = float(lbl.get("minZoom") or 0.0)
        box_area = float(lbl.get("boxArea") or 0.0)
        if not name or not pt or len(pt) < 2:
            continue
        # Exclude noisy micro-property clutter so street zoom stays ultra-clean.
        if kind == "property":
            continue

        if kind in ("ocean", "county", "major natural") or name in overview_municipalities:
            tier = "overview"
            rank = 1 if kind == "county" else (2 if kind == "ocean" else 0)
        elif kind in ("municipality", "major water", "district") or (
            kind == "area" and (min_z <= 2.2 or "airport" in name.lower())
        ):
            tier = "city"
            rank = 0 if kind == "municipality" else (1 if kind == "major water" else 2)
        elif kind in ("neighborhood", "area", "locality", "natural") or (
            kind == "water" and box_area >= 400000.0
        ):
            tier = "neighborhood"
            rank = 0 if kind == "neighborhood" else 1
        else:
            continue

        lon, lat = game_to_lonlat(float(pt[0]), float(pt[1]))
        label_features.append(
            {
                "type": "Feature",
                "id": f"label_{idx}",
                "properties": {
                    "class": "label",
                    "name": name,
                    "kind": kind,
                    "tier": tier,
                    "rank": rank,
                    "gameX": round(float(pt[0]), 1),
                    "gameY": round(float(pt[1]), 1),
                },
                "geometry": {"type": "Point", "coordinates": [lon, lat]},
            }
        )
        label_tier_counts[tier] += 1

    # -----------------------------------------------------------------------
    # 4. AUTOMATED ALIGNMENT SANITY CHECKS ACROSS 6 FAR-APART LANDMARKS
    # -----------------------------------------------------------------------
    landmarks_check = {
        "Vice City International Airport": (-2569.1, -768.6),
        "Downtown Vice": (-514.6, -46.9),
        "Vice Beach": (1353.6, 888.8),
        "Port Gellhorn": (-6500.6, 3967.7),
        "Ambrosia": (-2896.0, 3851.6),
        "Key Lento (Leonida Keys)": (-2609.0, -6326.3),
    }
    for lname, (gx, gy) in landmarks_check.items():
        # Verify at least one real building sits near each city/airport landmark
        near_bldg = any(
            math.hypot(b["cx"] - gx, b["cy"] - gy) < 650.0 for b in building_records
        )
        if not near_bldg:
            raise RuntimeError(
                f"Alignment check failed: no real buildings within 650m of {lname} ({gx}, {gy})"
            )

    # Verify VCIA paved runway polygons surround VCIA label cleanly
    vcia_hit = any(
        x0 - 450 <= -2569.1 <= x1 + 450 and y0 - 450 <= -768.6 <= y1 + 450
        for (x0, y0, x1, y1) in paved_boxes_game
    )
    if not vcia_hit:
        raise RuntimeError("Alignment check failed: VCIA label does not align with paved runways")

    # -----------------------------------------------------------------------
    # 5. WRITE ZERO-GC SPLIT `.geojson.gz` ASSETS + OPTIONAL CDN PUBLISH PACK
    # -----------------------------------------------------------------------
    packs = {
        "leonida_base": {
            "type": "FeatureCollection",
            "features": base_features,
        },
        "leonida_buildings": {
            "type": "FeatureCollection",
            "features": building_features,
        },
        "leonida_labels": {
            "type": "FeatureCollection",
            "features": label_features,
        },
    }

    assets_dir.mkdir(parents=True, exist_ok=True)
    if publish_dir is not None:
        publish_dir.mkdir(parents=True, exist_ok=True)

    manifest_files: Dict[str, Dict[str, object]] = {}
    for name, fc in packs.items():
        raw_bytes = json.dumps(fc, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
        gz_bytes = gzip.compress(raw_bytes, compresslevel=9, mtime=0)
        gz_path = assets_dir / f"{name}.geojson.gz"
        gz_path.write_bytes(gz_bytes)

        sha256 = hashlib.sha256(raw_bytes).hexdigest()
        manifest_files[f"{name}.geojson"] = {
            "features": len(fc["features"]),
            "rawBytes": len(raw_bytes),
            "gzipBytes": len(gz_bytes),
            "sha256": sha256,
        }

        if publish_dir is not None:
            (publish_dir / f"{name}.geojson").write_bytes(raw_bytes)
            (publish_dir / f"{name}.geojson.gz").write_bytes(gz_bytes)

    manifest = {
        "version": 2,
        "projection": {
            "type": "equatorial_inverse_mercator",
            "originGameX": ORIGIN_GAME_X,
            "originGameY": ORIGIN_GAME_Y,
            "earthRadiusMeters": EARTH_RADIUS_M,
        },
        "boundsGame": {
            "minX": -11500.0,
            "maxX": 4500.0,
            "minY": -9800.0,
            "maxY": 11200.0,
        },
        "attribution": [
            "Map vector data © Open GTA 6 Map (github.com/fbritoferreira/gta6), CC BY 4.0",
            "GTA VI 3D landmarks & labels © GTA VI Landmarks (map.gtadb.org), CC BY 4.0",
            "Vector renderer © MapLibre",
        ],
        "files": manifest_files,
    }
    if publish_dir is not None:
        (publish_dir / "manifest.json").write_text(
            json.dumps(manifest, indent=2), encoding="utf-8"
        )

    summary = {
        "land_polygons": land_count,
        "land_water_holes": hole_count,
        "surfaces": dict(surface_counts),
        "rails": rail_count,
        "roads": dict(road_counts),
        "gtadb_3d_meshes": meshes_extracted,
        "gtadb_3d_tiers": len(landmark_tiers),
        "surface_buildings_kept": len(kept_surface_buildings),
        "surface_buildings_superseded": superseded_count,
        "total_building_features": len(building_features),
        "enterable_buildings": len(enterable_groups),
        "enterable_features": enterable_feature_count,
        "labels": dict(label_tier_counts),
        "files": manifest_files,
    }
    print(json.dumps(summary, indent=2))
    return summary


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--open-gta6-dir",
        type=Path,
        default=Path("/tmp/open-gta6-inspect"),
        help="Path to local clone of github.com/fbritoferreira/gta6",
    )
    parser.add_argument(
        "--gtadb-dir",
        type=Path,
        default=Path("/tmp/gtadb-inspect"),
        help="Path to local clone of github.com/rolux/gtadb.org",
    )
    parser.add_argument(
        "--assets-dir",
        type=Path,
        default=Path("assets/data"),
        help="Output directory for bundled split .geojson.gz assets",
    )
    parser.add_argument(
        "--publish-dir",
        type=Path,
        default=None,
        help="Optional output directory (e.g. ../gta6-map-tiles/vector) for CDN sync",
    )
    args = parser.parse_args()
    build_pack(
        open_gta6_dir=args.open_gta6_dir,
        gtadb_dir=args.gtadb_dir,
        assets_dir=args.assets_dir,
        publish_dir=args.publish_dir,
    )


if __name__ == "__main__":
    main()
