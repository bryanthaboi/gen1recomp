#!/usr/bin/env python3
"""Build a local Black cartridge runtime and the Gen 1 Recompilation launcher.

The user supplies their game in the launcher. No ROM is used when compiling,
and neither a cartridge nor an extracted asset is copied to the build.
"""
import argparse
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / ".build/black-full"
BUILD = CACHE / "build"
EIDOS = ROOT / ".build/eidos"
GAME = ROOT / ".build/aletheia-pinned"
ADAPTER = ROOT / "native/black"
WIRE = ROOT / "src/core/game5/native"
RUNTIME_NOTICES = (
    "Aletheia-LEGAL.md", "Aletheia-LICENSE", "Eidos-LEGAL.md", "Eidos-LICENSE",
    "Eidos-GAMESPY-LICENSE.txt", "MbedTLS-LICENSE", "SDL3-LICENSE.txt", "WABT-LICENSE",
    "WAMR-LICENSE", "revisions.txt")
GAME_REV = "ef95029cbe28ea91a485103ecfdd3cfbdbd6289a"
EIDOS_REV = "fa9b6f1cea618ffc7653f867533cc99939df095b"
MAC = sys.platform == "darwin"


def run(*cmd, cwd=ROOT):
    print("+", *cmd, flush=True)
    subprocess.run(cmd, check=True, cwd=cwd)


def output(*cmd):
    return subprocess.check_output(cmd, text=True).strip()


def checkout(path, name, rev):
    if not path.exists():
        run("gh", "repo", "clone", "Project-Holon/" + name, path,
            "--", "--no-checkout", "--no-recurse-submodules", "--depth", "1")
        run("git", "-C", path, "fetch", "--depth", "1", "origin", rev)
        run("git", "-C", path, "checkout", "--detach", rev)
    if output("git", "-C", path, "rev-parse", "HEAD") != rev:
        sys.exit(f"Expected {name} {rev} at {path}. Keep other checkouts separate.")


def configure(args):
    checkout(GAME, "aletheia", GAME_REV)
    checkout(EIDOS, "eidos", EIDOS_REV)
    run(sys.executable, EIDOS / "tools/package_release.py", "placeholders", "--aletheia-root", GAME)
    run(sys.executable, ADAPTER / "integrate.py", EIDOS)
    os.environ.update({
        "EIDOS_ALCACHE_DIR": str(CACHE / "alcache"),
        "EIDOS_WASM_CACHE": str(CACHE / "toolchain"),
        "EIDOS_MBEDTLS_CACHE": str(CACHE / "mbedtls"),
        "EIDOS_SDL_CACHE": str(CACHE / "sdl"),
        "EIDOS_WAMR_CACHE": str(CACHE / "wamr"),
        "CMAKE_BUILD_PARALLEL_LEVEL": str(args.jobs),
    })
    if args.incremental:
        module = BUILD / "module"
        run("cmake", "--build", module, "--target", "eidos_boot")
        run(sys.executable, EIDOS / "tools/wasm_weakcheck.py",
            module / "eidos_boot.wasm", module / "CMakeFiles")
        run("cmake", "--build", BUILD / "host", "--parallel", str(args.host_jobs))
        return
    run(sys.executable, EIDOS / "tools/build64.py", "--fetch", "--release",
        "--build-dir", BUILD, "--aletheia-root", GAME, "--sdl3-prefix", args.sdl,
        "--host-jobs", str(args.host_jobs), "--relay", "", "--discord-app-id", "",
        *([] if args.optimize else ["--fast"]))


def client(folder):
    lib = folder / ("libblack.dylib" if MAC else "libblack.so")
    run(os.environ.get("CC", "cc"), "-std=c11", "-O2", "-Wall", "-Wextra", "-Werror",
        "-dynamiclib" if MAC else "-shared", "-fPIC", "-I", WIRE, ADAPTER / "client.c",
        "-o", lib)
    return lib


def check_idle(archive):
    # LÖVE can reopen its archive after launch, and a running launcher
    # can start another worker. Leave both halves of a live build intact.
    if archive.is_file() and shutil.which("lsof") and subprocess.run(
        ["lsof", "-nP", "-t", "-a", "-c", "love", "--", str(archive)],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    ).returncode == 0:
        sys.exit(f"LÖVE is running from {archive}. Use --output with another directory.")


def zip_mac_build(folder, triplet):
    """Package only the shipped files. Keep test profiles and the player's ROM out."""
    runtime = folder / "black-runtime" / triplet
    files = [folder / name for name in (
        "Black-Unova.love", "Open Launcher.command", "Play Black.command",
        "Play Black - Dual Screen.command")]
    files.extend(runtime / name for name in ("black-core", "libblack.dylib", "libSDL3.0.dylib", "wire.h"))
    notices = runtime / "licenses"
    files.extend(notices / name for name in RUNTIME_NOTICES)
    archive = folder.parent / f"Black-Unova-{triplet}.zip"
    with tempfile.TemporaryDirectory(dir=folder.parent) as tmp:
        candidate = Path(tmp) / archive.name
        with zipfile.ZipFile(candidate, "w", zipfile.ZIP_DEFLATED) as z:
            for path in files:
                z.write(path, "Black-Unova/" + path.relative_to(folder).as_posix())
            z.write(ROOT / "docs/black-start.txt", "Black-Unova/Read Me.txt")
            z.write(ROOT / "LICENSE.MD", "Black-Unova/LICENSE.MD")
        with zipfile.ZipFile(candidate) as z:
            bad = z.testzip()
            if bad:
                raise ValueError(f"Bad archive entry {bad}")
        candidate.replace(archive)
    print("Black launcher package", archive)


def package(args):
    machine = {"aarch64": "arm64", "arm64": "arm64", "x86_64": "x64"}[platform.machine()]
    triplet = ("osx-" if MAC else "linux-") + machine
    target = args.output / "black-runtime" / triplet
    archive = args.output / "Black-Unova.love"
    check_idle(archive)
    target.mkdir(parents=True, exist_ok=True)
    # Write a new inode before replacing a library or executable. A live
    # process may still have the previous revision mapped into memory.
    with tempfile.TemporaryDirectory(dir=target) as tmp:
        staging = Path(tmp)
        client(staging)
        if not args.client_only:
            # The source-tree launcher can reuse this build when its
            # process boundary still matches the checked-out Lua code.
            shutil.copyfile(WIRE / "wire.h", staging / "wire.h")
            core = staging / "black-core"
            shutil.copy2(BUILD / "host/eidos", core)
            if MAC:
                sdl = staging / "libSDL3.0.dylib"
                shutil.copy2(args.sdl / "lib" / sdl.name, sdl)
                link = next(line.strip().split(" (")[0] for line in
                            output("otool", "-L", core).splitlines() if "libSDL3" in line)
                run("install_name_tool", "-change", link, "@loader_path/" + sdl.name, core)
                run("codesign", "--force", "--sign", "-", core)
                run("codesign", "--verify", core)
            if not args.core_only:
                # Do not publish a new protocol until the entire Lua
                # archive passed the packer's checks.
                run("bash", ROOT / "scripts/pack_love.sh", "--output", staging / archive.name)
        check_idle(archive)
        for path in staging.iterdir():
            if path.name != archive.name:
                path.replace(target / path.name)
        if not (args.core_only or args.client_only):
            (staging / archive.name).replace(archive)
    if args.client_only:
        return
    notices = target / "licenses"
    notices.mkdir(exist_ok=True)
    for project, root, names in [
        ("Eidos", EIDOS, ["LICENSE", "LEGAL.md", "GAMESPY-LICENSE.txt"]),
        ("Aletheia", GAME, ["LICENSE", "LEGAL.md"]),
        ("SDL3", (args.sdl / "lib/libSDL3.0.dylib").resolve().parents[1] if MAC else args.sdl,
         ["LICENSE.txt"]),
        ("WABT", CACHE / "toolchain/wabt-1.0.37", ["LICENSE"]),
        ("WAMR", CACHE / "wamr/wasm-micro-runtime-WAMR-2.2.0", ["LICENSE"]),
        ("MbedTLS", CACHE / "mbedtls/mbedtls-3.6.7", ["LICENSE"]),
    ]:
        for name in names:
            if (root / name).is_file():
                shutil.copy2(root / name, notices / (project + "-" + name))
    (notices / "revisions.txt").write_text(
        f"https://github.com/Project-Holon/aletheia/tree/{GAME_REV}\n"
        f"https://github.com/Project-Holon/eidos/tree/{EIDOS_REV}\n")
    if not args.core_only:
        if MAC:
            for name, flags, setup in [
                ("Open Launcher", "--launcher ", ""),
                ("Play Black", "", ""),
                ("Play Black - Dual Screen", "", "export POKEPORT_BLACK_DUAL=1\n"),
            ]:
                start = args.output / (name + ".command")
                start.write_text(
                    '#!/bin/zsh\nset -eu\ncd "${0:A:h}"\n'
                    f'{setup}'
                    'player="${LOVE_BIN:-/Applications/love.app/Contents/MacOS/love}"\n'
                    'args=()\nif [[ -n "${BLACK_ROM:-}" ]]; then args+=("--rom=$BLACK_ROM"); fi\n'
                    f'exec "$player" "$PWD/Black-Unova.love" {flags}--game=black "${{args[@]}}"\n')
                start.chmod(0o755)
            if args.zip:
                zip_mac_build(args.output, triplet)
    print("Black runtime installed in", target)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--sdl", type=Path)
    parser.add_argument("--jobs", type=int, default=4)
    parser.add_argument("--host-jobs", type=int, default=3)
    parser.add_argument("--optimize", action="store_true", help="use the higher-memory -O2 host build")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--lua-only", action="store_true", help="build the portable Black-Unova.love without compiling")
    mode.add_argument("--incremental", action="store_true", help="rebuild configured trees after hook changes")
    mode.add_argument("--package-only", action="store_true", help="reuse the compiled core")
    mode.add_argument("--client-only", action="store_true", help="build just the transport for tests")
    parser.add_argument("--core-only", action="store_true", help="skip the .love archive")
    parser.add_argument("--zip", action="store_true", help="also save a portable Mac build beside the output directory")
    args = parser.parse_args()
    if args.lua_only:
        if args.core_only or args.zip:
            parser.error("--lua-only creates a portable .love archive")
        from ds_lua_package import package as package_lua
        archive = (args.output or ROOT / "dist/Black-Unova-Lua") / "Black-Unova.love"
        check_idle(archive)
        return package_lua(archive)
    if args.zip and (not MAC or args.core_only or args.client_only):
        parser.error("--zip requires a full Mac package")
    if not MAC and sys.platform != "linux":
        parser.error("this adapter currently requires macOS or Linux")
    args.output = (args.output or ROOT / "dist/Black-Unova").resolve()
    CACHE.mkdir(parents=True, exist_ok=True)
    if not args.sdl and not args.client_only:
        args.sdl = Path(output("pkg-config", "--variable=prefix", "sdl3"))
    if not args.package_only and not args.client_only:
        configure(args)
    package(args)


if __name__ == "__main__":
    main()
