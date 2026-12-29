"""Portable archive policy, independent of installed game data or SDKs."""
import os
import shutil
import subprocess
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
        self.assertIn("tools/rom_manifest_white.json", names)
        self.assertIn("src/import/gen5/BwOffsets.lua", names)
        self.assertIn("tools/rom_manifest_heartgold.json", names)
        self.assertIn("tools/rom_manifest_soulsilver.json", names)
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
                                "Open Launcher.command", "Play Black.command", "Play White.command"}
                    if default == "heartgold":
                        expected.update({"Play HeartGold.command", "Play SoulSilver.command"})
                        self.assertIn(b"--game=soulsilver", z.read(name + "/Play SoulSilver.command"))
                        for label in ("HeartGold", "SoulSilver"):
                            entry = folder / ("Play " + label + ".command")
                            var = label.upper() + "_ROM"
                            self.assertIn(var, entry.read_text())
                            if shutil.which("zsh"):
                                env = {**os.environ, "LOVE_BIN": "/bin/echo", var: "/tmp/Johto test.nds"}
                                args = subprocess.check_output([str(entry), "--slot=2"], env=env, text=True)
                                self.assertEqual(args.strip(), f"{folder.resolve() / (name + '.love')} "
                                                 f"--game={label.lower()} --slot=2 --rom={env[var]}")
                    self.assertEqual(set(z.namelist()), {name + "/" + entry for entry in expected})
                    command = z.read(name + "/Play Black.command")
                    self.assertIn(b"--game=black", command)
                    self.assertIn((name + ".love").encode(), command)
                    white = z.read(name + "/Play White.command")
                    self.assertIn(b"--game=white", white)
                    self.assertIn(b"--rom=$WHITE_ROM", white)
                    self.assertNotIn(b"BLACK_ROM", white)


class ReleaseNotes(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        root = Path(work.name).resolve()
        self.archive = root / "game.love"
        self.notes = root / "dist/release-notes/release-notes.md"
        self.local = root / "PATCH_NOTES.md"
        (root / "main.lua").write_text("return true")
        # Isolate the source inventory and external shell verifier. Exercise
        # the real archive writer and both modes of Python verification.
        for stub in (patch.object(payload, "ROOT", root),
                     patch.object(payload, "inventory", return_value={"main.lua"}),
                     patch.object(payload.subprocess, "run"),
                     patch.dict(os.environ, GITHUB_ACTIONS="true", POKEPORT_RELEASE_NOTES="true")):
            stub.start()
            self.addCleanup(stub.stop)

    def test_only_selected_artifact(self):
        self.notes.parent.mkdir(parents=True)
        self.notes.write_bytes(b"release notes\n")
        self.local.write_bytes(b"private")
        payload.package(self.archive)
        with ZipFile(self.archive) as z:
            self.assertCountEqual(z.namelist(), ["main.lua", "PATCH_NOTES.md"])
            self.assertEqual(z.read("PATCH_NOTES.md"), self.notes.read_bytes())
        self.local.unlink()  # Desktop verifies in a separate checkout.
        payload.verify(self.archive, release=True)
        self.notes.write_bytes(b"changed")
        with self.assertRaisesRegex(ValueError, "Stale package entry: PATCH_NOTES"):
            payload.verify(self.archive, release=True)
        self.notes.unlink()
        with self.assertRaisesRegex(ValueError, "Missing or linked"):
            payload.verify(self.archive, release=True)

    def test_clean_and_local_builds(self):
        with patch.dict(os.environ, POKEPORT_RELEASE_NOTES="false"):
            payload.package(self.archive)
            payload.verify(self.archive, release=True)
        self.local.write_text("private")
        self.notes.parent.mkdir(parents=True)
        self.notes.write_text("stale")
        with self.assertRaisesRegex(ValueError, "missing package entry: PATCH_NOTES"):
            payload.verify(self.archive, release=True)
        for disabled in ("GITHUB_ACTIONS", "POKEPORT_RELEASE_NOTES"):
            with self.subTest(disabled=disabled), patch.dict(os.environ, {disabled: "false"}):
                payload.package(self.archive)
                with ZipFile(self.archive) as z:
                    self.assertEqual(z.namelist(), ["main.lua"])

    def test_missing_and_linked_artifacts(self):
        self.local.write_text("private")
        self.notes.parent.mkdir(parents=True)
        with self.assertRaisesRegex(ValueError, "Missing or linked"):
            payload.package(self.archive)
        self.notes.symlink_to(self.local)
        with self.assertRaisesRegex(ValueError, "Missing or linked"):
            payload.package(self.archive)
        self.notes.unlink()
        self.notes.write_bytes(b"notes")
        target = self.notes.parent.rename(self.notes.parent.with_name("elsewhere"))
        self.notes.parent.symlink_to(target, target_is_directory=True)
        with self.assertRaisesRegex(ValueError, "Missing or linked"):
            payload.package(self.archive)
        self.assertFalse(self.archive.exists())

    def test_duplicate_notes(self):
        self.notes.parent.mkdir(parents=True)
        self.notes.write_bytes(b"notes")
        payload.package(self.archive)
        with ZipFile(self.archive, "a") as z, self.assertWarns(UserWarning):
            z.writestr("PATCH_NOTES.md", b"duplicate")
        with self.assertRaisesRegex(ValueError, "Duplicate package entry"):
            payload.verify(self.archive, release=True)


if __name__ == "__main__":
    unittest.main()
