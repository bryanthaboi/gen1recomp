#!/usr/bin/env python3
"""Package both DS games from the current checkout and the built Black runtime.

Run build_black.py first. The launcher, both games and the native client
protocol are part of the same archive on desktop and Android.
"""
import argparse
from pathlib import Path
import shutil
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile

from build_black import ROOT, RUNTIME_NOTICES, WIRE, check_idle, run

NAME = "Johto-Unova"
TARGET = "osx-arm64"


def copy_game(source, target):
    """Reuse the verified payload verbatim. Reject stale or incomplete builds."""
    shutil.copy2(source, target)
    run("bash", ROOT / "scripts/switch/verify_payload.sh", target)
    with ZipFile(target) as game:
        names = set(game.namelist())
        if len(names) != len(game.namelist()) or game.testzip() is not None:
            raise ValueError(f"Corrupt or duplicate entry in {source}")
        required = ("main.lua", "conf.lua", "src/import/LauncherView.lua",
                    "src/core/Game4.lua", "src/core/game4/frontier/App.lua",
                    "src/core/game4/pokeathlon/Course.lua", "src/core/game4/Credits.lua",
                    "src/import/gen4/Tables.lua", "src/core/Game5.lua",
                    "src/core/game5/native/wire.h", "src/core/game5/native/Client.lua",
                    "src/core/game5/native/SingleRelearn.lua", "src/core/game5/Audio.lua",
                    "tools/rom_manifest_heartgold.json", "tools/rom_manifest_black.json")
        for path in required:
            if path not in names or game.read(path) != (ROOT / path).read_bytes():
                raise ValueError(f"Repackage Black before combining. Missing or outdated {path}")


def package(base, output):
    output.parent.mkdir(parents=True, exist_ok=True)
    archive = output / (NAME + ".love")
    check_idle(archive)
    runtime = Path("black-runtime") / TARGET
    if (base / runtime / "wire.h").read_bytes() != (WIRE / "wire.h").read_bytes():
        raise ValueError("Black runtime has a different frame protocol")
    with TemporaryDirectory(dir=output.parent) as work:
        tmp = Path(work)
        bundle = tmp / NAME
        bundle.mkdir()
        copy_game(base / "Black-Unova.love", bundle / archive.name)
        for path in ("black-core", "libblack.dylib", "libSDL3.0.dylib", "wire.h"):
            dest = bundle / runtime / path
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(base / runtime / path, dest)
            if path != "wire.h":
                run("codesign", "--verify", dest)
        licenses = bundle / runtime / "licenses"
        licenses.mkdir(exist_ok=True)
        for name in RUNTIME_NOTICES:
            shutil.copy2(base / runtime / "licenses" / name, licenses / name)
        shutil.copy2(ROOT / "LICENSE.MD", bundle)
        shutil.copy2(ROOT / "docs/johto-unova-start.txt", bundle / "Read Me.txt")
        for title, flags in (("Open Launcher", "--launcher --game=heartgold"),
                             ("Play HeartGold", "--game=heartgold"), ("Play Black", "--game=black")):
            entry = bundle / (title + ".command")
            entry.write_text('#!/bin/zsh\nset -eu\ncd "${0:A:h}"\n'
                             'player="${LOVE_BIN:-/Applications/love.app/Contents/MacOS/love}"\n'
                             f'exec "$player" "$PWD/{archive.name}" {flags}\n')
            entry.chmod(0o755)
            run("/bin/zsh", "-n", entry)
        zip_path = output.parent / f"{NAME}-{TARGET}.zip"
        with ZipFile(tmp / zip_path.name, "w", ZIP_DEFLATED) as z:
            for file in sorted(bundle.rglob("*")):
                if file.is_file():
                    z.write(file, file.relative_to(tmp))
        with ZipFile(tmp / zip_path.name) as z:
            assert z.testzip() is None
        check_idle(archive)
        if output.exists():
            if not archive.is_file() or output.is_symlink():
                raise ValueError("Choose a new build folder")
            # Only replace files we own. Never delete added files or saves.
            for file in sorted(bundle.rglob("*")):
                if file.is_file():
                    dest = output / file.relative_to(bundle)
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    file.replace(dest)
        else:
            bundle.rename(output)
        (tmp / zip_path.name).replace(zip_path)
    print("Combined launcher", output / "Open Launcher.command")
    print("Portable package", zip_path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", type=Path, default=ROOT / "dist/Black-Unova")
    parser.add_argument("--output", type=Path, default=ROOT / "dist" / NAME)
    args = parser.parse_args()
    package(args.base.resolve(), args.output.absolute())
