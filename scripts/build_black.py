#!/usr/bin/env python3
"""Build the portable Black game and launcher commands."""
import argparse
from pathlib import Path

from ds_lua_package import ROOT, bundle


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / "dist/Black-Unova")
    parser.add_argument("--zip", action="store_true", help="also save a launcher ZIP beside the output directory")
    args = parser.parse_args()
    bundle(args.output, "Black-Unova", "black", args.zip)
