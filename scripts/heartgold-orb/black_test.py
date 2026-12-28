"""Run one to four independent Black checks in muted, offline OrbStack guests."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack
import os
from pathlib import Path
import re
import shutil
import subprocess
import uuid


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
CACHE = ROOT / ".build/black-full"
JOBS = ROOT / ".build/black-orb"
CHECKPOINTS = {
    "unit": {0}, "fresh": {0}, "intro": {0}, "love": {0, 1},
    "continue": {1}, "skins": {1}, "accept": {1}, "decline": {1},
    "pair": {2}, "spin": {2}, "compare": {1},
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cases", nargs="+", metavar="MODE:TEST[:SAVE[:PARTNER]]",
                        help="Scenario and optional checkpoint names in .build/black-full/qa")
    parser.add_argument("--capture", help="One named frame in a single case")
    args = parser.parse_args()
    if len(args.cases) > 4 or (args.capture and len(args.cases) != 1):
        parser.error("Use up to four cases, or one case with --capture")
    if args.capture and not re.fullmatch(r"[a-zA-Z0-9_-]+", args.capture):
        parser.error("Invalid capture name")
    env = dict(os.environ, HG_ORB_GAME="black")
    env.setdefault("BLACK_ORB_RUNTIME", str(CACHE / "orb-host/runtime"))
    if (CACHE / "qa/extract/eidos_manifest.json").is_file():
        env.setdefault("BLACK_ORB_DATA", str(CACHE / "qa/extract"))
    if not Path(env.get("BLACK_ROM", "")).is_file():
        parser.error("Set BLACK_ROM to the supplied English Black .nds file")
    with ExitStack() as stack:
        jobs = []
        for case in args.cases:
            parts = case.split(":")
            if not 2 <= len(parts) <= 4 or not all(re.fullmatch(r"[A-Za-z0-9_-]+", p) for p in parts):
                parser.error(f"Invalid case {case}")
            mode, test, *saves = parts
            if mode not in CHECKPOINTS:
                parser.error(f"Unknown guest mode {mode}")
            if len(saves) not in CHECKPOINTS[mode]:
                parser.error(f"Wrong number of saves for {mode}")
            directory = {"love": "drivers", "unit": "engine"}.get(mode, "black")
            if mode == "compare":
                if test not in {"command", "dex"}:
                    parser.error("Choose command or dex for a melonDS comparison")
            elif not (ROOT / "tests" / directory / (test + ".lua")).is_file():
                parser.error(f"Missing test {test}")
            job = JOBS / ("input-" + uuid.uuid4().hex)
            job.mkdir(parents=True)
            stack.callback(shutil.rmtree, job)
            out = job / "out"
            out.mkdir()
            (out / "scenario").write_text(f"{mode} {test}\n")
            for name, dest in zip(saves, ("black.sav", "partner.sav")):
                source = CACHE / "qa" / name / "saves/pokeblack.sav"
                if not source.is_file() or source.stat().st_size != 524288:
                    parser.error(f"Missing or invalid checkpoint {name}")
                shutil.copyfile(source, out / dest)
            if args.capture:
                (out / "capture").write_text(args.capture + "\n")
            jobs.append(job.name)
        # The shared runner accounts for its own per-job locks and limits.
        # Keep each guest's input alive until every subprocess has exited.
        def run(job):
            return subprocess.run(
                ["bash", HERE / "orb.sh", "run", "black", "--", "bash",
                 "/project/scripts/heartgold-orb/black_guest.sh"],
                cwd=ROOT, env=dict(env, HG_ORB_FROM=job),
            ).returncode

        with ThreadPoolExecutor(max_workers=len(jobs)) as workers:
            results = list(workers.map(run, jobs))
        return next((code for code in results if code), 0)


if __name__ == "__main__":
    raise SystemExit(main())
