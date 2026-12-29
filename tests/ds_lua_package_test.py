"""Portable archive policy, independent of installed game data or SDKs."""
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
import ds_lua_package as payload


class LuaPackage(unittest.TestCase):
    def test_inventory(self):
        with patch.object(Path, "rglob", side_effect=AssertionError("untracked scan")):
            names = payload.inventory()
        self.assertIn("src/core/game5/Story.lua", names)
        self.assertIn("src/core/game5/script/Commands.lua", names)
        self.assertIn("src/core/game5/Audio.lua", names)
        self.assertIn("tools/rom_manifest_black.json", names)
        self.assertIn("tools/rom_manifest_heartgold.json", names)
        self.assertFalse(any("/game5/native/" in n for n in names))

    def test_untracked_files(self):
        tracked = payload.subprocess.check_output(["git", "ls-files", "-z"], cwd=payload.ROOT)
        tracked = tracked.replace(b"PATCH_NOTES.md\0", b"").replace(b"src/core/game5/Story.lua\0", b"")
        with patch.object(payload.subprocess, "check_output", return_value=tracked):
            names = payload.inventory()
            self.assertNotIn("PATCH_NOTES.md", names)
            self.assertNotIn("src/core/game5/Story.lua", names)

    def test_exclusions(self):
        for path in ("src/core/game5/native/Client.lua", "src/core/game5/native/wire.h",
                     "assets/generated/private.png", "data/generated/private.lua", "src/tests/test.lua",
                     "src/test_bad.lua", "data/saves/slot1.lua", "assets/rom.nds", "assets/libblack.so",
                     "assets/black.sav", "assets/private.narc", "assets/private.sdat", "tests/gen5/file.lua"):
            with self.subTest(path=path):
                self.assertFalse(payload.runtime_file(path))

    def test_reject_stale_missing_or_extra_files(self):
        with tempfile.TemporaryDirectory() as work, patch.object(payload, "inventory", return_value={"main.lua"}):
            archive = Path(work) / "game.love"
            for name in ("extra", "stale", "missing"):
                with self.subTest(name=name), ZipFile(archive, "w") as z:
                    if name == "extra":
                        z.write(payload.ROOT / "main.lua", "main.lua")
                        z.writestr("saves/black/slot1.lua", "dummy")
                    if name == "stale":
                        z.writestr("main.lua", "old code")
                with self.assertRaises(ValueError):
                    payload.verify(archive)

    def test_release_stamp(self):
        name = "src/core/Version.lua"
        with tempfile.TemporaryDirectory() as work, patch.object(payload, "inventory", return_value={name}):
            archive = Path(work) / "game.love"
            original = (payload.ROOT / name).read_bytes()
            stamped = original.replace(b"0.0.0-dev", b"1.2.3", 1)
            for extra in (b"", b" -- modified"):
                with ZipFile(archive, "w") as z:
                    z.writestr(name, stamped + extra)
                    z.writestr("build-info.json", "{}")
                if extra:
                    with self.assertRaises(ValueError):
                        payload.verify(archive, release=True)
                else:
                    payload.verify(archive, release=True)
                    with self.assertRaises(ValueError):
                        payload.verify(archive)

    def test_launcher_bundles(self):
        with tempfile.TemporaryDirectory() as work, patch.object(payload, "inventory", return_value={"main.lua"}):
            for name, default in (("Black-Unova", "black"), ("Johto-Unova", "heartgold")):
                folder = Path(work) / name
                folder.mkdir()
                (folder / (name + ".love")).touch()
                private = folder / "slot1.lua"
                private.write_text("untouched")
                payload.bundle(folder, name, default, True)
                self.assertEqual(private.read_text(), "untouched")
                with ZipFile(Path(work) / (name + "-osx-arm64.zip")) as z:
                    expected = {name + ".love", "Read Me.txt", "LICENSE.MD",
                                "Open Launcher.command", "Play Black.command"}
                    if default == "heartgold":
                        expected.add("Play HeartGold.command")
                    self.assertEqual(set(z.namelist()), {name + "/" + entry for entry in expected})
                    command = z.read(name + "/Play Black.command")
                    self.assertIn(b"--game=black", command)
                    self.assertIn((name + ".love").encode(), command)


if __name__ == "__main__":
    unittest.main()
