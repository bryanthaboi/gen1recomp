#!/usr/bin/env python3
"""Build the portable HeartGold, SoulSilver, Black and White game and launcher commands."""
import argparse
from pathlib import Path

from ds_lua_package import ROOT, bundle

NAME = "Johto-Unova"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / "dist" / NAME)
    args = parser.parse_args()
    bundle(args.output, NAME, "heartgold", True)
