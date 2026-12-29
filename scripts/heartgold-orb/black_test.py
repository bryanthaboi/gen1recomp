"""Run up to four independent Black checks in muted, offline OrbStack guests."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import re
import subprocess


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


def scenario(case):
    mode, _, name = case.partition(":")
    if not re.fullmatch(r"[a-z0-9_]+", name):
        raise ValueError(f"Invalid case {case}, use MODE:TEST without save arguments")
    if mode == "love" and name in {"smoke", "route", "music"}:
        path = ROOT / "tests/drivers" / f"black_{name}.lua"
    elif mode == "unit" and name.startswith("test_black_"):
        path = ROOT / "tests/gen5" / f"{name}.lua"
    elif mode == "mod" and name in {"gen5_host", "gen5_battle", "gen5_storage"}:
        path = ROOT / "tests/modkit/cases" / f"{name}.lua"
    else:
        raise ValueError(f"Unsupported Black check {case}")
    if not path.is_file():
        raise ValueError(f"Missing test {path.name}")
    return mode, name


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cases", nargs="+", metavar="MODE:TEST",
                        help="love:smoke, love:music, love:route, unit:test_black_maps or mod:gen5_host")
    parser.add_argument("--capture", help="Save a named frame from one route or smoke check")
    args = parser.parse_args()
    if len(args.cases) > 4:
        parser.error("Use up to four cases")
    try:
        cases = [scenario(case) for case in args.cases]
    except ValueError as exc:
        parser.error(str(exc))
    if args.capture is not None and (len(cases) != 1 or args.cases[0] not in {"love:route", "love:smoke"}
                                     or not re.fullmatch(r"[A-Za-z0-9_-]+", args.capture)):
        parser.error("Use --capture FRAME with a single route or smoke check")
    if os.getenv("BLACK_ORB_ARCHIVE") and any(mode != "love" for mode, _ in cases):
        parser.error("Only love checks launch a packaged game")
    rom = Path(os.getenv("BLACK_ROM", ""))
    if not rom.is_file():
        parser.error("Set BLACK_ROM to the supplied English Black .nds file")
    env = dict(os.environ, HG_ORB_GAME="black", BLACK_ROM=str(rom.resolve()))
    env.pop("HG_ORB_FROM", None)

    def run(case):
        cmd = ["bash", HERE / "orb.sh", "run", "black", "--", "bash",
               "/project/scripts/heartgold-orb/black_guest.sh", *case]
        if args.capture:
            cmd.append(args.capture)
        return subprocess.run(cmd, cwd=ROOT, env=env).returncode

    with ThreadPoolExecutor(max_workers=len(cases)) as pool:
        results = list(pool.map(run, cases))
    return next((code for code in results if code), 0)


if __name__ == "__main__":
    raise SystemExit(main())
