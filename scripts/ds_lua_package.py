"""Build and check a portable Lua payload independently of compatibility builds."""
import json
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile

ROOT = Path(__file__).resolve().parents[1]
DS_CODES = {"black": "IRBO", "heartgold": "IPKE"}
REQUIRED = {
    "main.lua", "conf.lua", "LICENSE.MD", "src/import/gen5/ANIMAENGINE_LICENSE",
    "src/core/Game4.lua", "src/core/Game5.lua", "src/import/ExtractThread.lua",
    "src/import/RomExtractorGen4.lua", "src/import/RomExtractorGen5.lua",
    "src/import/gen5/Cart.lua", "src/import/gen5/MenuTables.lua",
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
                or name in {"assets/launcher/current_theme_sheet.bin", "assets/launcher/lucide/LICENSE"})
    return False


def inventory():
    # Only ship tracked inputs, including optional release notes.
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
    for optional in ("PATCH_NOTES.md", "mobile/ios/app-repo.json"):
        if optional in names and (ROOT / optional).is_file():
            files.add(optional)
    for name in files:
        path = ROOT / name
        if name not in names or not path.is_file() or path.resolve() != path:
            raise ValueError(f"Missing, untracked or linked package input: {name}")
    return files


def verify(archive):
    expected = inventory()
    with ZipFile(archive) as game:
        names = game.namelist()
        if len(set(names)) != len(names):
            raise ValueError("Duplicate Lua package entry")
        mismatch = expected ^ set(names)
        if mismatch:
            raise ValueError(f"Unexpected or missing Lua package entry: {min(mismatch)}")
        for name in names:
            if game.read(name) != (ROOT / name).read_bytes():
                raise ValueError(f"Stale Lua package entry: {name}")


def package(archive):
    archive = Path(archive).absolute()
    archive.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=archive.parent) as tmp:
        staged = Path(tmp) / archive.name
        with ZipFile(staged, "w", ZIP_DEFLATED) as game:
            for name in sorted(inventory()):
                game.write(ROOT / name, name)
        verify(staged)
        subprocess.run(["bash", ROOT / "scripts/switch/verify_payload.sh", staged], check=True)
        staged.replace(archive)
    print("Portable Lua game", archive)


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--verify", action="store_true")
    args = parser.parse_args()
    (verify if args.verify else package)(args.archive)
