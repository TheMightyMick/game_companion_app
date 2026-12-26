#!/usr/bin/env python3
"""
Local CORS-enabled HTTP tile preview server for Milestone 3 hybrid raster tiles.

Usage:
    python3 tools/serve_local_tiles.py --dir /tmp/gta6-hybrid-preview --port 8081

Then run Flutter Web with:
    flutter run -d chrome --dart-define=GTA6_TILES_BASE_URL=http://localhost:8081
"""

from __future__ import annotations

import argparse
import functools
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


class _CorsTileRequestHandler(SimpleHTTPRequestHandler):
    extensions_map = {
        **SimpleHTTPRequestHandler.extensions_map,
        ".webp": "image/webp",
        ".json": "application/json",
        ".geojson": "application/geo+json",
    }

    def end_headers(self) -> None:
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, HEAD, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "*")
        self.send_header("Cache-Control", "public, max-age=300")
        super().end_headers()

    def do_OPTIONS(self) -> None:
        self.send_response(204)
        self.end_headers()

    def log_message(self, format: str, *args: object) -> None:
        # Log only errors (4xx/5xx) so Chrome tile bursts don't flood stdout
        if len(args) >= 2 and str(args[1]).startswith(("4", "5")):
            super().log_message(format, *args)


def main() -> None:
    parser = argparse.ArgumentParser(description="Serve local hybrid raster tiles with CORS headers.")
    parser.add_argument(
        "--dir",
        type=Path,
        required=True,
        help="Directory containing `day/{z}/{x}/{y}.webp` and `night/{z}/{x}/{y}.webp`.",
    )
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8081)
    args = parser.parse_args()

    if not args.dir.is_dir():
        raise SystemExit(f"Tile directory does not exist: {args.dir}")

    handler = functools.partial(_CorsTileRequestHandler, directory=str(args.dir.resolve()))
    server = ThreadingHTTPServer((args.host, args.port), handler)
    print(f"Serving CORS hybrid tiles from {args.dir.resolve()} at http://{args.host}:{args.port}")
    print(f"Run Flutter Web with: flutter run -d chrome --dart-define=GTA6_TILES_BASE_URL=http://localhost:{args.port}")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped local tile server.")
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
