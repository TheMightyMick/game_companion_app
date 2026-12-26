# game_companion_sdk

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## GTA 6 High-Zoom Map Tiles (`z=5` / `z=6`)

GTA 6 (`gta6`) currently streams native tiles for `z=2..4` from GitHub Pages (`day/{z}/{y}/{x}.jpg`) and smoothly overzooms up to `maxZoom: 7.0`.

To slice crisp `256×256` `z=5` (and optionally `z=6`) tiles from a high-resolution Leonida source image—automatically skipping uniform `#3090B0` ocean tiles so the tile repo stays lightweight:

```bash
pip install pillow
python3 tools/generate_gta6_tiles.py \
  --input /path/to/leonida_highres.png \
  --output /path/to/gta6-map-tiles/day \
  --zooms 5,6
```

Use `--format webp` or `--format png` if you switch the URL template extension, or `--dry-run` to preview the exact tile index ranges (`z=5`: `x=17..83, y=17..103`; `z=6`: `x=34..167, y=34..206`).

After pushing the generated folders to `gta6-map-tiles`, enable them in one line inside `lib/sdk/registry/game_registry.dart` under `'gta6'`:

```dart
maxNativeZoom: 5, // or 6 once z=6 tiles are published
```

