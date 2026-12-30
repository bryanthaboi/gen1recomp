"""Offline runner regression tests. No guest, cartridge or save required."""
import os
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile


ROOT = Path(__file__).resolve().parents[1]
ORB = ROOT / "scripts/heartgold-orb"
RUNNER = runpy.run_path(str(ORB / "black_test.py"))


class BlackRunner(unittest.TestCase):
    def test_scenarios(self):
        for name in ("love:smoke", "love:route", "love:music", "unit:test_black_maps",
                     "mod:gen5_host", "mod:gen5_battle", "mod:gen5_storage"):
            self.assertEqual(RUNNER["scenario"](name), tuple(name.split(":")))
        for invalid in ("love:smoke:slot", "fresh:single_intro", "love:../route",
                        "pair:subway:a:b", "unit:../../main", "compare:dex:save"):
            with self.assertRaises(ValueError):
                RUNNER["scenario"](invalid)

    def test_batch_isolation_and_exit(self):
        with patch.dict(os.environ, {"BLACK_ROM": str(__file__), "HG_ORB_FROM": "prior"}, clear=True), \
                patch("sys.argv", ["black_test.py", "love:music", "unit:test_black_maps"]), \
                patch("subprocess.run") as run:
            run.side_effect = lambda cmd, **kw: subprocess.CompletedProcess(cmd, 7 if cmd[-1] == "music" else 0)
            self.assertEqual(RUNNER["main"](), 7)
            self.assertEqual(run.call_count, 2)
            for args, kwargs in run.call_args_list:
                self.assertEqual(args[0][-3], "/project/scripts/heartgold-orb/black_guest.sh")
                self.assertNotIn("HG_ORB_FROM", kwargs["env"])
                self.assertEqual(kwargs["env"]["HG_ORB_GAME"], "black")

    def test_reject_stale_archive_before_guest(self):
        with tempfile.TemporaryDirectory() as folder:
            archive = Path(folder) / "Johto-Unova.love"
            with ZipFile(archive, "w") as package:
                package.writestr("main.lua", "return")
            slot = Path(folder) / "slot.lua"
            slot.write_text("return {}")
            env = dict(os.environ, HG_ORB_GAME="black", BLACK_ORB_ARCHIVE=str(archive),
                       BLACK_ROM=str(slot), HEARTGOLD_ROM=str(slot))
            for cmd in ([ORB / "orb.sh", "run", "black", "--", "true"],
                        [ORB / "johto-unova-test.sh", folder, slot, slot]):
                result = subprocess.run(["bash", *cmd], cwd=ROOT, env=env, capture_output=True, text=True)
                self.assertEqual(result.returncode, 64, result.stderr)
                self.assertIn("stale", result.stderr.lower())
            self.assertEqual(slot.read_text(), "return {}")


if __name__ == "__main__":
    unittest.main()
