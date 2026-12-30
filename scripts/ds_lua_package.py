"""Build and verify the shared portable game archive."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile

ROOT = Path(__file__).resolve().parents[1]
DS_CODES = {"black": "IRBO", "white": "IRAO", "heartgold": "IPKE", "soulsilver": "IPGE"}
REQUIRED = {
    "main.lua", "conf.lua", "LICENSE.MD", "src/import/gen5/ANIMAENGINE_LICENSE",
    "src/core/Game4.lua", "src/core/Game5.lua", "src/import/ExtractThread.lua",
    "src/import/RomExtractorGen4.lua", "src/import/RomExtractorGen5.lua",
    "src/import/gen5/Cart.lua", "src/import/gen5/MenuTables.lua", "src/import/gen5/BwOffsets.lua",
    "src/core/game5/Field.lua", "src/core/game5/Battle.lua", "src/core/game5/Persistence.lua",
    "tools/save-editor/App.lua", "assets/models/nds.mesh", "assets/models/nds.txt",
    "assets/labels/gold.png", "assets/labels/silver.png",
}


def runtime_file(name):
    parts = Path(name).parts
    if any(p.startswith(".") or p.lower() in {"generated", "saves", "tests", "test", "fixtures"}
           for p in parts):
        return False
    if name.startswith("src/core/game5/native/"):
        return False
    if name.startswith(("src/", "tools/save-editor/", "data/")):
        return name.endswith(".lua") and not (parts[-1].startswith("test_") or name.endswith("_test.lua"))
    if name.startswith("assets/"):
        return (Path(name).suffix in {".png", ".ogv", ".cfg", ".txt", ".ttf", ".md", ".webp",
                                      ".json", ".mesh", ".svg"}
                or name in {"assets/launcher/current_theme_sheet.bin", "assets/launcher/ember/intro.ogg",
                             "assets/launcher/lucide/LICENSE"})
    return False


def inventory():
    # Local files, including a stray PATCH_NOTES.md, are not release inputs.
    tracked = subprocess.check_output(
        ["git", "ls-files", "-z"], cwd=ROOT)
    names = set(tracked.decode().split("\0"))
    files = REQUIRED | {n for n in names if n and runtime_file(n)}
    versions = (ROOT / "src/core/GameVersion.lua").read_text()
    files.update(re.findall(r'manifest\s*=\s*"(tools/rom_manifest\w*\.json)"', versions))
    for game, code in DS_CODES.items():
        name = f"tools/rom_manifest_{game}.json"
        manifest = json.loads((ROOT / name).read_bytes())
        row = re.search(rf"\n  {game} = {{(.*?)\n  }},", versions, re.S)
        if (not row or name not in files or manifest.get("gameCode") != code
                or f'sha1 = "{manifest.get("romSha1")}"' not in row[1]):
            raise ValueError(f"{game} import manifest mismatch")
    optional = "mobile/ios/app-repo.json"
    if optional in names and (ROOT / optional).is_file():
        files.add(optional)
    for name in files:
        path = ROOT / name
        if name not in names or not path.is_file() or path.resolve() != path:
            raise ValueError(f"Missing, untracked or linked package input: {name}")
    return files


def package_inputs():
    sources = {name: ROOT / name for name in inventory()}
    # Both the packing and verification jobs download the same run's artifact.
    if os.environ.get("GITHUB_ACTIONS") == "true" and os.environ.get("POKEPORT_RELEASE_NOTES") == "true":
        notes = ROOT / "dist/release-notes/release-notes.md"
        if notes.resolve() != notes or not notes.is_file():
            raise ValueError("Missing or linked release notes artifact")
        sources["PATCH_NOTES.md"] = notes
    return sources


def verify(archive, *, release=False):
    sources = package_inputs()
    with ZipFile(archive) as game:
        names = game.namelist()
        if len(set(names)) != len(names):
            raise ValueError("Duplicate package entry")
        if release and "build-info.json" in names:
            json.loads(game.read("build-info.json"))
            names.remove("build-info.json")
        mismatch = sources.keys() ^ set(names)
        if mismatch:
            raise ValueError(f"Unexpected or missing package entry: {min(mismatch)}")
        for name in names:
            actual, source = game.read(name), sources[name].read_bytes()
            if release and name == "src/core/Version.lua":
                stamp = re.search(rb'engine\s*=\s*"(\d+\.\d+\.\d+)"', actual)
                if stamp:
                    source = re.sub(rb'(engine\s*=\s*")[^"]*"', rb'\g<1>' + stamp[1] + b'"', source, count=1)
            if actual != source:
                raise ValueError(f"Stale package entry: {name}")


def check_idle(archive):
    # LÖVE can reopen the game by name using offsets from the original ZIP.
    if archive.is_file() and shutil.which("lsof") and subprocess.run(
        ["lsof", "-nP", "-t", "-a", "-c", "love", "--", str(archive)],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    ).returncode == 0:
        raise SystemExit(f"LÖVE is running from {archive}. Choose a new output directory.")


def package(archive):
    archive = Path(archive).absolute()
    archive.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=archive.parent) as tmp:
        staged = Path(tmp) / archive.name
        with ZipFile(staged, "w", ZIP_DEFLATED) as game:
            for name, source in sorted(package_inputs().items()):
                game.write(source, name)
        verify(staged)
        subprocess.run(["bash", ROOT / "scripts/switch/verify_payload.sh", staged], check=True)
        check_idle(archive)
        staged.replace(archive)


def bundle(output, name, default, zipped):
    """Publish only the files generated here. Never zip an existing output tree."""
    output = output.absolute()
    archive = output / (name + ".love")
    if output.is_symlink() or (output.exists() and any(output.iterdir()) and not archive.is_file()):
        raise ValueError("Choose a new build folder")
    check_idle(archive)
    output.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=output.parent) as tmp:
        stage = Path(tmp) / name
        package(stage / archive.name)
        shutil.copy2(ROOT / "LICENSE.MD", stage)
        guide = "black" if default == "black" else "johto-unova"
        shutil.copy2(ROOT / "docs" / (guide + "-start.txt"), stage / "Read Me.txt")
        commands = {"Open Launcher": default, "Play Black": "black", "Play White": "white"}
        if default == "heartgold":
            commands["Play HeartGold"] = "heartgold"
            commands["Play SoulSilver"] = "soulsilver"
        for title, version in commands.items():
            entry = stage / (title + ".command")
            flags = ("--launcher " if title == "Open Launcher" else "") + f"--game={version}"
            rom_var = version.upper() + "_ROM"
            rom_arg = (f'if [[ -n "${{{rom_var}:-}}" ]]; then args+=("--rom=${rom_var}"); fi\n'
                       if title.startswith("Play ") else "")
            entry.write_text('#!/bin/zsh\nset -eu\ncd "${0:A:h}"\n'
                             'player="${LOVE_BIN:-/Applications/love.app/Contents/MacOS/love}"\n'
                             'args=("$@")\n' +
                             rom_arg +
                             f'exec "$player" "$PWD/{archive.name}" {flags} "${{args[@]}}"\n')
            entry.chmod(0o755)
        files = sorted(stage.iterdir())
        if zipped:
            candidate = Path(tmp) / f"{name}-osx-arm64.zip"
            with ZipFile(candidate, "w", ZIP_DEFLATED) as z:
                for path in files:
                    z.write(path, path.relative_to(tmp))
            with ZipFile(candidate) as z:
                if z.testzip() is not None:
                    raise ValueError("Damaged launcher ZIP")
        check_idle(archive)
        output.mkdir(exist_ok=True)
        for path in files:
            path.replace(output / path.name)
        if zipped:
            candidate.replace(output.parent / candidate.name)
            print("Launcher ZIP", output.parent / candidate.name)
    print("Portable game", archive)


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--verify", action="store_true", help="check a prebuilt game including release stamps")
    args = parser.parse_args()
    if args.verify:
        verify(args.archive, release=True)
    else:
        package(args.archive)
