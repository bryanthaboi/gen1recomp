#!/usr/bin/env python3
"""Build a signed Android test APK for HeartGold, SoulSilver, Black and White.

Run build_johto_unova.py first. Set ANDROID_HOME to an SDK with platform
36, Build Tools 36.0.0 and NDK 28.2.13676358. Use JDK 17.
"""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from zipfile import ZipFile

from build_johto_unova import NAME
from ds_lua_package import ROOT, verify as verify_game

NDK = "28.2.13676358"
ID = "com.theboisclub.pokemonred.johtounova"
ABI = "arm64-v8a"
BRIDGE = "liblibrashader_bridge.so"
APK = "Gen1Recomp-Johto-Unova-arm64.apk"
VERSION_CODE = 3
VERSION_NAME = f"HG-BW.{VERSION_CODE}"


def update(path, data):
    if not path.exists() or path.read_bytes() != data:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)


def stage_bridge(source, ndk, native_dir):
    # As in build_android.sh, only converting new presets needs ShaderFX.
    prebuilt = os.getenv("SHADERFX_BRIDGE_ANDROID_DIR")
    bridge = Path(prebuilt or source / "app/src/main/jniLibs") / ABI / BRIDGE
    if bridge.is_file():
        toolchains = ndk / "toolchains/llvm/prebuilt"
        libcxx = next(toolchains.glob("*/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so"))
        subprocess.run(["bash", ROOT / "scripts/android_bridge_link_check.sh", bridge, libcxx],
                       env=dict(os.environ, ANDROID_NDK_HOME=str(ndk)), check=True)
        shutil.copy2(bridge, native_dir / BRIDGE)
    elif os.getenv("SHADERFX_BRIDGE_REQUIRED") == "1" or prebuilt:
        raise SystemExit(f"Missing requested ShaderFX bridge at {bridge}")
    else:
        (native_dir / BRIDGE).unlink(missing_ok=True)
        print("No ShaderFX bridge. Existing converted presets will still work.")


def stage(project, sdk, ndk, build):
    # Copy only project inputs under version control. Existing build products,
    # user settings and signing keys stay in the original Android tree.
    source = ROOT / "mobile/android"
    tracked = subprocess.check_output(["git", "ls-files", "-z", "--", "."], cwd=source)
    for name in tracked.decode().split("\0"):
        if not name or Path(name).name in (BRIDGE, "local.properties", "game.love"):
            continue
        path = source / name
        if path.resolve() != path or path.suffix in (".jks", ".keystore", ".so"):
            raise ValueError(f"Unexpected Android input: {name}")
        dest = project / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(path, dest)
    update(project / "local.properties", f"sdk.dir={sdk}\n".encode())
    # SDL2 polls one sensor queue without blocking. New NDK headers
    # removed pollAll; pollOnce with the same zero timeout suffices.
    sensor = project / "love/src/jni/SDL2/src/sensor/android/SDL_androidsensor.c"
    update(sensor, sensor.read_bytes().replace(b"ALooper_pollAll(0,", b"ALooper_pollOnce(0,"))
    modplug = project / "love/src/jni/libmodplug-0.8.8.4/Android.mk"
    update(modplug, modplug.read_bytes().replace(b"LOCAL_CPPFLAGS  :=", b"LOCAL_CPPFLAGS  := -std=c++14"))
    for sub in ("love", "app"):
        path = project / sub / "build.gradle"
        text = path.read_text().replace("25.2.9519653", NDK)
        if sub == "love":
            text = text.replace("minSdk 19", "minSdk 28")
            text = text.replace("abiFilters 'armeabi-v7a', 'arm64-v8a'", "abiFilters 'arm64-v8a'")
            text = text.replace("abiFilters += 'x86_64'", "")
        else:
            if text.count("minSdk 19") != 1:
                raise ValueError("Check the minimum SDK and ABI filters")
            text = text.replace("minSdk 19", "minSdk 28\n        ndk { abiFilters 'arm64-v8a' }")
            text = text.replace("    buildTypes {", """    packaging {
        jniLibs { useLegacyPackaging = true }
    }
    buildTypes {""")
        path.write_text(text)
    assets = project / "app/src/embed/assets"
    assets.mkdir(parents=True, exist_ok=True)
    native_dir = project / "app/src/main/jniLibs" / ABI
    native_dir.mkdir(parents=True, exist_ok=True)
    stage_bridge(source, ndk, native_dir)
    update(assets / "game.love", (build / (NAME + ".love")).read_bytes())
    update(assets / "licenses/LICENSE.MD", (ROOT / "LICENSE.MD").read_bytes())


def assemble(project, jobs):
    args = ["./gradlew", "--no-daemon", f"--max-workers={jobs}",
            "-Papp.application_id=" + ID, "-Papp.name=Gen1Recomp Johto + Unova",
            f"-Papp.version_name={VERSION_NAME}", f"-Papp.version_code={VERSION_CODE}",
            ":app:assembleEmbedNoRecordDebug"]
    subprocess.run(args, cwd=project, check=True)
    [apk] = (project / "app/build/outputs/apk/embedNoRecord/debug").glob("*.apk")
    return apk


def verify(apk, sdk, build, dest):
    tools = sdk / "build-tools/36.0.0"
    subprocess.run([tools / "apksigner", "verify", "--verbose", apk], check=True)
    subprocess.run([tools / "zipalign", "-c", "-P", "16", "4", apk], check=True)
    badging = subprocess.check_output([tools / "aapt", "dump", "badging", apk], text=True)
    assert f"package: name='{ID}' versionCode='{VERSION_CODE}' versionName='{VERSION_NAME}'" in badging
    assert "sdkVersion:'28'" in badging
    assert "native-code: 'arm64-v8a'" in badging
    manifest = subprocess.check_output([tools / "aapt", "dump", "xmltree", apk, "AndroidManifest.xml"], text=True)
    assert any("extractNativeLibs" in row and "0xffffffff" in row for row in manifest.splitlines())
    with ZipFile(apk) as z:
        assert z.testzip() is None
        assert len(z.namelist()) == len(set(z.namelist()))
        assert apk.stat().st_size - sum(i.compress_size for i in z.infolist()) < 2 * 1024 * 1024
        assert z.read("assets/game.love") == (build / (NAME + ".love")).read_bytes()
        assert z.read(f"lib/{ABI}/liblove.so")[:5] == b"\x7fELF\x02"
        for name in z.namelist():
            if Path(name).name.startswith(("libblack", "black-core")) or "black-runtime/" in name:
                raise ValueError(f"Unexpected Android library or asset: {name}")
        assert not any(n.lower().endswith((".sav", ".nds", ".pk4", ".pk5", ".pgf", ".sdat", ".narc")) for n in z.namelist())
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        shutil.copy2(apk, tmp)
        (Path(tmp) / apk.name).replace(dest)
    print("Signed test APK", dest)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build", type=Path, default=ROOT / "dist" / NAME)
    parser.add_argument("--output", type=Path, default=ROOT / "dist/android/johto-unova" / APK)
    parser.add_argument("--jobs", type=int, default=4)
    args = parser.parse_args()
    home = os.getenv("ANDROID_HOME") or os.getenv("ANDROID_SDK_ROOT")
    if not home:
        parser.error("Set ANDROID_HOME to the Android SDK")
    sdk = Path(home).resolve()
    ndk = sdk / "ndk" / NDK
    build = args.build.resolve()
    payload = build / (NAME + ".love")
    required = [ndk / "build/cmake/android.toolchain.cmake", sdk / "platforms/android-36/android.jar", payload]
    required.extend(sdk / "build-tools/36.0.0" / tool for tool in ("apksigner", "zipalign", "aapt"))
    for path in required:
        if not path.is_file():
            parser.error(f"Missing {path}")
    verify_game(payload)
    with tempfile.TemporaryDirectory(prefix="johto-unova-") as work:
        project = Path(work) / "project"
        stage(project, sdk, ndk, build)
        verify(assemble(project, args.jobs), sdk, build, args.output.absolute())
