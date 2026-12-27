#!/usr/bin/env python3
"""Build clean-room CC BY 4.0 GTA 6 / Leonida POI catalog (`gta6_map_pois.json`).

Fuses two verified CC BY 4.0 community datasets into our `MapPointOfInterest`
JSON schema projected onto `GameCoordinateProjection.gta6` (`[-16384..+16384]`):
  1. `fbritoferreira/gta6` (Open GTA 6 Map, CC BY 4.0):
       - `public/data/locations.json` (collectibles, activities, shops, spawns)
       - `public/data/places.json`    (named venues & real-life counterparts)
       - `public/data/districts.json` (district polygons for region enrichment)
  2. `rolux/gtadb.org` (GTA VI Landmarks, CC BY 4.0):
       - `map/data/6/landmarks.json`  (enterable & property tag enrichment)

Usage:
  python3 tools/build_gta6_pois.py \
    --open-gta6-dir /tmp/fbritoferreira-gta6 \
    --gtadb-dir /tmp/gtadb.org \
    --output assets/data/gta6_map_pois.json \
    --remap-wiki-dir assets/data
"""

from __future__ import annotations

import argparse
import json
import math
import re
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Tuple

# Exact bounds of gta6 base map coverage (`GameRegistry`)
BASE_MIN_X = -12032.0
BASE_MAX_X = 5120.0
BASE_MIN_Y = -10112.0
BASE_MAX_Y = 12032.0

# Deduplication thresholds mirroring `fbritoferreira/gta6/src/merge.ts`
SAME_SPOT_UNITS = 1.0
EXACT_UNITS = 0.05
NEAR_UNITS = 0.5

# Map `fbritoferreira/gta6` (kind, type) -> (category, subCategory, isCollectable)
COLLECTIBLE_KINDS = {
    "flamingo",
    "card",
    "magazine",
    "underwater",
    "playlist",
    "treasure",
    "doubloon",
    "bookswap",
    "bottle",
    "mural",
    "streetart",
    "watch",
    "package",  # All 441 Hidden Packages included per Milestone 4 scope
}

WORLD_ACTIVITY_KINDS = {
    "meditation",
    "hoop",
    "arcade",
    "range",
    "bret",
    "gang",
    "bank",
    "smash",
    "payday",
    "fishing",
}

RACE_KINDS = {"race", "drone"}
CHALLENGE_KINDS = {"stunt", "bridge", "knife", "basejump"}

PROPERTY_FOOD_TYPES = {"Nightclub", "Strip club"}
PROPERTY_LEISURE_TYPES = {"Gym", "Golf", "Cinema"}
PROPERTY_BUILDING_TYPES = {"Landmark"}


def map_units_to_game(mx: float, my: float) -> Tuple[float, float]:
    """Convert fbritoferreira/gta6 1024-unit grid to GTA 6 meter coords."""
    return (round(mx * 32.0 - 16384.0, 1), round(16384.0 - my * 32.0, 1))


def norm_text(s: str) -> str:
    return re.sub(r"[^a-z0-9]+", " ", s.lower()).strip()


def words_set(*parts: Optional[str]) -> set[str]:
    joined = norm_text(" ".join(p for p in parts if p))
    return {
        re.sub(r"s$", "", w)
        for w in joined.split()
        if len(w) > 2 and w not in {"the", "and"}
    }


def merge_places(
    locations: List[Dict[str, Any]],
    places: List[Dict[str, Any]],
) -> List[Dict[str, Any]]:
    """Mirror `fbritoferreira/gta6/src/merge.ts` deduplicating places into locations."""
    by_name: Dict[str, List[Dict[str, Any]]] = defaultdict(list)
    by_kind: Dict[str, List[Dict[str, Any]]] = defaultdict(list)
    by_id: Dict[str, Dict[str, Any]] = {}
    out: Dict[str, Dict[str, Any]] = {}

    for loc in locations:
        copy = dict(loc)
        copy["_origin"] = "locations"
        out[copy["id"]] = copy
        by_id[copy["id"]] = copy
        by_name[norm_text(copy.get("name", ""))].append(copy)
        by_kind[copy.get("kind", "")].append(copy)

    kept_places: List[Dict[str, Any]] = []
    for p in places:
        px, py = float(p["x"]), float(p["y"])

        def dist(l: Dict[str, Any]) -> float:
            return math.hypot(float(l["x"]) - px, float(l["y"]) - py)

        twin: Optional[Dict[str, Any]] = None
        same_as = p.get("same_as")
        if same_as and same_as in by_id:
            twin = by_id[same_as]
        if twin is None:
            name_matches = [
                l for l in by_name.get(norm_text(p.get("name", "")), [])
                if dist(l) < SAME_SPOT_UNITS
            ]
            if name_matches:
                name_matches.sort(key=dist)
                twin = name_matches[0]
        if twin is None:
            kind_list = by_kind.get(p.get("kind", ""), [])
            for l in kind_list:
                if dist(l) < EXACT_UNITS:
                    twin = l
                    break
        if twin is None:
            p_words = words_set(p.get("name"), p.get("service"))
            near_matches = [
                l for l in by_kind.get(p.get("kind", ""), [])
                if dist(l) < NEAR_UNITS
                and (words_set(l.get("name"), l.get("type")) & p_words)
            ]
            if near_matches:
                near_matches.sort(key=dist)
                twin = near_matches[0]

        if twin is None:
            copy = dict(p)
            copy["_origin"] = "places"
            kept_places.append(copy)
        else:
            target = out[twin["id"]]
            if p.get("area"):
                target["area"] = p["area"]
            if p.get("real_life") and not target.get("real_life"):
                target["real_life"] = p["real_life"]
            if p.get("service") and not target.get("service"):
                target["service"] = p["service"]
            if p.get("id", "").startswith("L"):
                target["_gtadb_id"] = p["id"]

    return list(out.values()) + kept_places


def point_in_ring(x: float, y: float, ring: Sequence[Sequence[float]]) -> bool:
    inside = False
    n = len(ring)
    if n < 3:
        return False
    j = n - 1
    for i in range(n):
        xi, yi = ring[i][0], ring[i][1]
        xj, yj = ring[j][0], ring[j][1]
        if ((yi > y) != (yj > y)) and (
            x < (xj - xi) * (y - yi) / ((yj - yi) or 1e-12) + xi
        ):
            inside = not inside
        j = i
    return inside


def build_district_lookup(districts: List[Dict[str, Any]]):
    indexed = []
    for d in districts:
        rings = d.get("rings") or []
        if not rings:
            continue
        xs = [pt[0] for ring in rings for pt in ring]
        ys = [pt[1] for ring in rings for pt in ring]
        indexed.append((min(xs), max(xs), min(ys), max(ys), d["name"], rings))

    def lookup(mx: float, my: float) -> Optional[str]:
        for minx, maxx, miny, maxy, name, rings in indexed:
            if not (minx <= mx <= maxx and miny <= my <= maxy):
                continue
            for ring in rings:
                if point_in_ring(mx, my, ring):
                    return name
        return None

    return lookup


def classify_item(item: Dict[str, Any]) -> Optional[Tuple[str, str, bool]]:
    """Map a merged CC BY 4.0 item to `(category, subCategory, isCollectable)`.

    Returns `None` for out-of-scope micro-filler (random events, ATMs, bus stops,
    yellow loot boxes, generic parked vehicles, ordinary street food, etc.).
    """
    kind = (item.get("kind") or "").strip().lower()
    item_type = (item.get("type") or "").strip()
    service = (item.get("service") or "").strip()
    origin = item.get("_origin", "locations")

    # 1. Shops & Customization
    if kind == "shop":
        if item_type == "Mod shop" or "mod shop" in service.lower():
            return ("shops_customization", "vehicle_workshops", False)
        if item_type in {"Clothes shop", "Shoe shop"} or "clothes" in service.lower():
            return ("shops_customization", "clothing_stores", False)
        if item_type == "Hair salon" or "hair salon" in service.lower():
            return ("shops_customization", "salons_barbers", False)
        if item_type == "Ammu-Nation" or "gun shop" in service.lower():
            return ("shops_customization", "weapon_shops", False)
        if item_type == "Tattoo parlour" or "tattoo" in service.lower():
            return ("shops_customization", "tattoo_parlors", False)
        return None

    if kind == "fence":
        if item_type == "Pay 'n' Spray" or "pay 'n' spray" in service.lower():
            return ("shops_customization", "vehicle_workshops", False)
        if item_type == "Fence" or "fence" in service.lower():
            return ("shops_customization", "weapon_shops", False)
        return None

    # 2. Safehouses & Properties
    if kind == "safehouse":
        return ("safehouses_properties", "safehouses", False)

    if kind == "food":
        if item_type in PROPERTY_FOOD_TYPES or any(
            t in service.lower() for t in ("nightclub", "strip club")
        ):
            return ("safehouses_properties", "properties", False)
        return None

    if kind == "leisure":
        if item_type in PROPERTY_LEISURE_TYPES or any(
            t in service.lower() for t in ("cinema", "golf", "gym")
        ):
            return ("safehouses_properties", "properties", False)
        return None

    if kind == "building" and origin == "locations":
        if item_type in PROPERTY_BUILDING_TYPES:
            return ("safehouses_properties", "properties", False)
        return None

    # 3. Activities & Challenges
    if kind in WORLD_ACTIVITY_KINDS:
        return ("activities", "world_activities", True)
    if kind in RACE_KINDS:
        return ("activities", "races", True)
    if kind in CHALLENGE_KINDS:
        return ("activities", "challenges", True)

    # 4. Collectibles & Secrets
    if kind in COLLECTIBLE_KINDS:
        return ("collectibles_secrets", "collectibles", True)
    if kind == "easteregg":
        return ("collectibles_secrets", "secrets_easter_eggs", True)
    if kind == "waink":
        return ("collectibles_secrets", "wildlife_scans", True)

    # 5. Rare Vehicles & Pickups
    if kind == "vehicle":
        if item_type in {"Vehicle request", "Vehicle spawn"}:
            return ("rare_spawns", "vehicle_spawns", False)
        # Curated Standout Vehicles: keep only vehicles belonging to a named
        # in-game Set (`Set: ...`), excluding generic parked spawns.
        desc = item.get("description") or ""
        if item_type == "Standout vehicle" and "Set:" in desc:
            return ("rare_spawns", "vehicle_spawns", False)
        return None

    if kind == "weapon":
        return ("rare_spawns", "weapon_pickups", True)

    return None


def clean_description(item: Dict[str, Any], region: str) -> str:
    desc = (item.get("description") or "").strip()
    if desc:
        return desc
    parts: List[str] = []
    item_type = (item.get("type") or item.get("service") or "").strip()
    if item_type:
        parts.append(item_type)
    if region and region != "Leonida":
        parts.append(f"Located in {region}.")
    real_life = (item.get("real_life") or "").strip()
    if real_life:
        parts.append(f"Inspired by {real_life}.")
    if parts:
        return " — ".join(parts[:2]) + (f" {parts[2]}" if len(parts) > 2 else "")
    return f"{item.get('name', 'Location')} in {region}."


def build_pois(
    open_gta6_dir: Path,
    gtadb_dir: Path,
    max_standout_set_vehicles: int = 120,
) -> List[Dict[str, Any]]:
    locations = json.loads((open_gta6_dir / "public/data/locations.json").read_text())
    places = json.loads((open_gta6_dir / "public/data/places.json").read_text())
    districts = json.loads((open_gta6_dir / "public/data/districts.json").read_text())

    gtadb_landmarks: Dict[str, Any] = {}
    lm_path = gtadb_dir / "map/data/6/landmarks.json"
    if lm_path.exists():
        gtadb_landmarks = json.loads(lm_path.read_text())

    # Index gtadb enterable landmarks by rough spatial grid (50m cells) for fast enrichment
    enterable_grid: Dict[Tuple[int, int], List[Tuple[float, float, str]]] = defaultdict(list)
    for lid, row in gtadb_landmarks.items():
        if not isinstance(row, list) or len(row) < 7:
            continue
        xy = row[1]
        tags = row[6] if isinstance(row[6], list) else []
        if isinstance(xy, list) and len(xy) >= 2 and "enterable" in tags:
            gx, gy = float(xy[0]), float(xy[1])
            enterable_grid[(int(gx // 50), int(gy // 50))].append((gx, gy, lid))

    def is_near_gtadb_enterable(gx: float, gy: float, gtadb_id: Optional[str]) -> bool:
        if gtadb_id and gtadb_id in gtadb_landmarks:
            row = gtadb_landmarks[gtadb_id]
            if isinstance(row, list) and len(row) >= 7 and "enterable" in (row[6] or []):
                return True
        cx, cy = int(gx // 50), int(gy // 50)
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for ex, ey, _ in enterable_grid.get((cx + dx, cy + dy), ()):
                    if math.hypot(gx - ex, gy - ey) <= 35.0:
                        return True
        return False

    district_at = build_district_lookup(districts)
    merged = merge_places(locations, places)

    # First pass: collect candidate POIs, capping named Standout Vehicles evenly across Sets
    standout_by_set: Dict[str, List[Dict[str, Any]]] = defaultdict(list)
    non_standout: List[Tuple[Dict[str, Any], Tuple[str, str, bool]]] = []

    for item in merged:
        classified = classify_item(item)
        if classified is None:
            continue
        if (
            item.get("kind") == "vehicle"
            and item.get("type") == "Standout vehicle"
        ):
            m = re.search(r"Set:\s*([^;]+)", item.get("description") or "")
            set_name = m.group(1).strip() if m else "Other"
            standout_by_set[set_name].append(item)
        else:
            non_standout.append((item, classified))

    # Round-robin across named Standout Vehicle Sets so every set is represented
    # cleanly while staying within the curated ~157 vehicle_spawns budget.
    curated_standouts: List[Tuple[Dict[str, Any], Tuple[str, str, bool]]] = []
    if standout_by_set:
        set_names = sorted(standout_by_set.keys())
        for s in set_names:
            standout_by_set[s].sort(key=lambda x: x["id"])
        idx = 0
        while len(curated_standouts) < max_standout_set_vehicles:
            added_any = False
            for s in set_names:
                arr = standout_by_set[s]
                if idx < len(arr):
                    curated_standouts.append(
                        (arr[idx], ("rare_spawns", "vehicle_spawns", False))
                    )
                    added_any = True
                    if len(curated_standouts) >= max_standout_set_vehicles:
                        break
            if not added_any:
                break
            idx += 1

    all_selected = non_standout + curated_standouts

    seen_ids: set[str] = set()
    pois: List[Dict[str, Any]] = []

    for item, (category, sub_category, is_collectable) in all_selected:
        raw_id = str(item["id"]).strip()
        if not raw_id or raw_id in seen_ids:
            continue
        mx = float(item["x"])
        my = float(item["y"])
        gx, gy = map_units_to_game(mx, my)
        if not (
            math.isfinite(gx)
            and math.isfinite(gy)
            and BASE_MIN_X <= gx <= BASE_MAX_X
            and BASE_MIN_Y <= gy <= BASE_MAX_Y
        ):
            continue

        seen_ids.add(raw_id)
        name = (item.get("name") or item.get("type") or raw_id).strip()
        region = (
            (item.get("area") or "").strip()
            or district_at(mx, my)
            or (item.get("region") or "").strip().title()
            or "Leonida"
        )
        desc = clean_description(item, region)

        gtadb_id = item.get("_gtadb_id") or (raw_id if raw_id.startswith("L") else None)
        enterable = is_near_gtadb_enterable(gx, gy, gtadb_id)

        tags: List[str] = []
        src_kind = (item.get("kind") or "").strip()
        src_type = (item.get("type") or item.get("service") or "").strip()
        if src_kind:
            tags.append(src_kind)
        if src_type and src_type.lower() != src_kind.lower():
            tags.append(src_type)
        if enterable:
            tags.append("enterable")
        if item.get("edition") == "ultimate":
            tags.append("ultimate_edition")

        metadata: Dict[str, Any] = {"source": "open-gta6-map-cc-by-4.0"}
        if src_type:
            metadata["sourceType"] = src_type
        if item.get("real_life"):
            metadata["realLife"] = item["real_life"]
        if item.get("edition"):
            metadata["edition"] = item["edition"]
        if enterable:
            metadata["enterable"] = True

        poi_obj: Dict[str, Any] = {
            "id": raw_id,
            "name": name,
            "category": category,
            "subCategory": sub_category,
            "gameX": gx,
            "gameY": gy,
            "description": desc,
            "isCollectable": is_collectable,
            "region": region,
            "tags": tags,
            "metadata": metadata,
        }
        pois.append(poi_obj)

    # Deterministic order: category -> subCategory -> id
    pois.sort(key=lambda p: (p["category"], p["subCategory"], p["id"]))
    return pois


def remap_wiki_cross_references(wiki_dir: Path, pois: List[Dict[str, Any]]) -> Dict[str, str]:
    """Map the 19 legacy Milestone 0 placeholder POI IDs in `gta6_*.json` to real CC BY 4.0 POIs."""
    by_sub: Dict[str, List[Dict[str, Any]]] = defaultdict(list)
    for p in pois:
        by_sub[p["subCategory"]].append(p)

    def pick_best(
        sub: str,
        target_x: float,
        target_y: float,
        name_hint: Optional[str] = None,
        exclude: Optional[set[str]] = None,
    ) -> str:
        exclude = exclude or set()
        candidates = [p for p in by_sub[sub] if p["id"] not in exclude]
        if name_hint:
            hinted = [
                p for p in candidates
                if name_hint.lower() in (p["name"] + " " + p["description"] + " " + (p.get("region") or "")).lower()
            ]
            if hinted:
                candidates = hinted
        candidates.sort(key=lambda p: math.hypot(p["gameX"] - target_x, p["gameY"] - target_y))
        return candidates[0]["id"]

    used: set[str] = set()
    # Real Leonida anchor coordinates:
    # Vice City / Vice Beach: (800, -400), Downtown VC: (-400, -100)
    # Port Gellhorn: (-6800, 1800), Ambrosia: (-2900, 4200)
    # Grassrivers: (-5200, -2400), Leonida Keys: (-4500, -7200), Mount Kalaga: (-3500, 8200)
    specs = [
        ("vc_workshop_ocean_beach", "vehicle_workshops", 800, -400, None),
        ("pg_workshop_industrial", "vehicle_workshops", -6800, 1800, None),
        ("vc_clothing_ocean_drive", "clothing_stores", 900, -500, None),
        ("vc_clothing_didier", "clothing_stores", -300, -100, None),
        ("lk_clothing_key_largo", "clothing_stores", -4500, -7200, None),
        ("vc_salon_starfish", "salons_barbers", 300, -300, None),
        ("pg_barber_docks", "salons_barbers", -6800, 1800, None),
        ("vc_tattoo_wynwood", "tattoo_parlors", -400, 400, None),
        ("pg_tattoo_harbor", "tattoo_parlors", -6800, 1800, None),
        ("vc_ammu_downtown", "weapon_shops", -400, -100, "Ammu-Nation"),
        ("amb_gunshop_heartland", "weapon_shops", -2900, 4200, "Ammu-Nation"),
        ("pg_safehouse_motel", "safehouses", -6800, 1800, None),
        ("lk_safehouse_stilt_house", "safehouses", -4500, -7200, None),
        ("amb_property_ranch", "properties", -2900, 4200, None),
        ("vc_race_ocean_sprint", "races", 800, -400, None),
        ("amb_race_dirt_oval", "races", -2900, 4200, None),
        ("gr_activity_airboat_tour", "world_activities", -5200, -2400, None),
        ("lk_activity_reef_dive", "world_activities", -4500, -7200, None),
        ("vc_challenge_pier_jump", "challenges", 800, -400, "Stunt"),
        ("mk_challenge_canyon_wingsuit", "challenges", -3500, 8200, None),
        ("vc_spawn_banshee_gts", "vehicle_spawns", 300, -300, None),
        ("gr_spawn_airboat_pro", "vehicle_spawns", -5200, -2400, None),
        ("mk_spawn_seaplane", "vehicle_spawns", -3500, 8200, None),
        ("pg_pickup_heavy_sniper", "weapon_pickups", -6800, 1800, None),
        ("mk_pickup_machete", "weapon_pickups", -3500, 8200, None),
    ]

    mapping: Dict[str, str] = {}
    for legacy_id, sub, tx, ty, hint in specs:
        picked = pick_best(sub, tx, ty, name_hint=hint, exclude=used)
        mapping[legacy_id] = picked
        used.add(picked)

    wiki_files = [
        "gta6_vehicles.json",
        "gta6_weapons.json",
        "gta6_clothing.json",
        "gta6_styles.json",
        "gta6_activities.json",
    ]
    for fname in wiki_files:
        fpath = wiki_dir / fname
        if not fpath.exists():
            continue
        items = json.loads(fpath.read_text())
        changed = False
        for item in items:
            rel = item.get("relatedPoiId")
            if rel in mapping:
                item["relatedPoiId"] = mapping[rel]
                changed = True
            locs = item.get("locationPoiIds")
            if isinstance(locs, list):
                new_locs = [mapping.get(x, x) for x in locs]
                if new_locs != locs:
                    item["locationPoiIds"] = new_locs
                    changed = True
        if changed:
            fpath.write_text(json.dumps(items, indent=2, ensure_ascii=False) + "\n")

    return mapping


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--open-gta6-dir", type=Path, required=True)
    parser.add_argument("--gtadb-dir", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--remap-wiki-dir", type=Path, default=None)
    parser.add_argument("--max-standout-vehicles", type=int, default=120)
    args = parser.parse_args()

    pois = build_pois(
        args.open_gta6_dir,
        args.gtadb_dir,
        max_standout_set_vehicles=args.max_standout_vehicles,
    )

    # Compact JSON keeps assets lean while staying standard UTF-8 JSON
    encoded = json.dumps(pois, separators=(",", ":"), ensure_ascii=False)
    args.output.write_text(encoded + "\n")

    cat_counts = Counter(p["category"] for p in pois)
    sub_counts = Counter((p["category"], p["subCategory"]) for p in pois)
    collectable_count = sum(1 for p in pois if p["isCollectable"])

    print(f"Wrote {len(pois)} POIs ({len(encoded):,} bytes) -> {args.output}")
    print(f"Collectable POIs: {collectable_count}")
    for cat, cnt in sorted(cat_counts.items()):
        print(f"  {cat}: {cnt}")
        for (c, sub), scnt in sorted(sub_counts.items()):
            if c == cat:
                print(f"    - {sub}: {scnt}")

    if args.remap_wiki_dir is not None:
        mapping = remap_wiki_cross_references(args.remap_wiki_dir, pois)
        print(f"Remapped {len(mapping)} legacy wiki POI IDs in {args.remap_wiki_dir}:")
        for k, v in sorted(mapping.items()):
            print(f"  {k} -> {v}")


if __name__ == "__main__":
    main()
