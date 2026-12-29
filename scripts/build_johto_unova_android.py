#!/usr/bin/env python3
"""Build a side-by-side Android test APK for both DS games.

For Lua use build_johto_unova.py --lua-only, then this script --lua-only.
For compatibility run build_black.py and build_johto_unova.py first. Supply ANDROID_HOME with
platform 36, Build Tools 36.0.0 and NDK 28.2.13676358. Install CMake, Ninja
and JDK 17. Use --fetch on the first run to populate SDL and Gradle caches.
"""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from zipfile import ZipFile

from build_black import CACHE, ROOT, RUNTIME_NOTICES, run
from build_johto_unova import NAME, TARGET


WORK = ROOT / ".build/ds-game/android"
PROJECT = WORK / "project"
NDK = "28.2.13676358"
ID = "com.theboisclub.pokemonred.johtounova"
ABI = "arm64-v8a"
BRIDGE = "liblibrashader_bridge.so"
SDL = "SDL3-3.4.18"
SDL_SHA256 = "9c75cf16330322c217dedd2e0609f1124f1b54b8633e763467b4684d0f4334a3"
APK = "Gen1Recomp-HeartGold-Black-arm64.apk"
VERSION_CODE = 3
VERSION_NAME = f"HG-BW.{VERSION_CODE}"


def update(path, data):
    if not path.exists() or path.read_bytes() != data:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)


def sdl_archive(fetch):
    source = CACHE / "sdl/downloads" / (SDL + ".tar.gz")
    if source.is_file():
        if hashlib.sha256(source.read_bytes()).hexdigest() != SDL_SHA256:
            raise SystemExit(f"Unexpected SDL archive at {source}")
        return source
    if not fetch:
        raise SystemExit(f"Place the SDL release archive at {source} or run with --fetch")
    source.parent.mkdir(parents=True, exist_ok=True)
    version = SDL.removeprefix("SDL3-")
    url = f"https://github.com/libsdl-org/SDL/releases/download/release-{version}/{source.name}"
    with tempfile.TemporaryDirectory(dir=source.parent) as tmp:
        downloaded = Path(tmp) / source.name
        run("curl", "--fail", "--location", url, "--output", downloaded)
        if hashlib.sha256(downloaded.read_bytes()).hexdigest() != SDL_SHA256:
            raise SystemExit("Unexpected SDL download checksum")
        downloaded.replace(source)
    return source


def native(ndk, jobs, source):
    if not (WORK / SDL / "CMakeLists.txt").is_file():
        run("tar", "-xzf", source, "-C", WORK)
    # SDL's Android backend needs a JVM even on some file lookup failures.
    # The worker is a separate POSIX process. LÖVE owns the Activity, audio,
    # display, controllers and document picker. Select SDL's Unix backends
    # in a private source copy, keeping the NDK's ABI and libc unchanged.
    headless = WORK / "worker-sdl"
    if not (headless / "CMakeLists.txt").is_file():
        shutil.copytree(WORK / SDL, headless, dirs_exist_ok=True)
    for path, before, after in (
        ("CMakeLists.txt", "SDL_DetectCMakePlatform()",
         "SDL_DetectCMakePlatform()\nset(ANDROID OFF)\nset(UNIX ON)"),
        ("include/SDL3/SDL_platform_defines.h", "#if defined(ANDROID) || defined(__ANDROID__)",
         "#if 0 // This build runs in a POSIX worker process with no Android Activity."),
    ):
        original = (WORK / SDL / path).read_text()
        if original.count(before) != 1:
            raise RuntimeError(f"Check the SDL platform adapter in {path}")
        update(headless / path, original.replace(before, after).encode())
    flags = ["-G", "Ninja", "-DCMAKE_TOOLCHAIN_FILE=" + str(ndk / "build/cmake/android.toolchain.cmake"),
             "-DANDROID_ABI=" + ABI, "-DANDROID_PLATFORM=android-28",
             "-DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON", "-DCMAKE_BUILD_TYPE=Release"]
    off = ("SHARED TEST_LIBRARY TESTS EXAMPLES HIDAPI HAPTIC CAMERA SENSOR VULKAN GPU OPENGL "
           "OPENGLES RENDER JOYSTICK AUDIO VIDEO POWER TRAY DIALOG PROCESS RPATH")
    run("cmake", "-S", headless, "-B", WORK / "posix", *flags,
        "-DSDL_STATIC=ON", "-DSDL_PTHREADS_PRIVATE=ON", "-DSDL_UNIX_CONSOLE_BUILD=ON",
        "-DCMAKE_DISABLE_FIND_PACKAGE_PkgConfig=ON",
        *["-DSDL_" + name + "=OFF" for name in off.split()])
    run("cmake", "--build", WORK / "posix", "--target", "SDL3-static", "-j", str(jobs))
    run("cmake", "-S", ROOT / "native/black/android", "-B", WORK / "core", *flags,
        "-DANDROID_STL=c++_static", "-DSDL3_DIR=" + str(WORK / "posix"))
    run("cmake", "--build", WORK / "core", "-j", str(jobs))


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


def stage(sdk, ndk, build, lua_only=False):
    # Keep the ordinary Android build, identity, manifest and assets intact.
    source = ROOT / "mobile/android"
    ignore = shutil.ignore_patterns(".gradle", ".cxx", "build", "local.properties", "game.love",
                                    ".DS_Store", "armeabi-v7a", "x86", "x86_64", "*.keystore", "*.jks",
                                    BRIDGE, "libblack*.so")
    shutil.copytree(source, PROJECT, dirs_exist_ok=True, ignore=ignore)
    update(PROJECT / "local.properties", f"sdk.dir={sdk}\n".encode())
    # SDL2 polls one sensor queue without blocking. New NDK headers
    # removed pollAll; pollOnce with the same zero timeout suffices.
    sensor = PROJECT / "love/src/jni/SDL2/src/sensor/android/SDL_androidsensor.c"
    update(sensor, sensor.read_bytes().replace(b"ALooper_pollAll(0,", b"ALooper_pollOnce(0,"))
    modplug = PROJECT / "love/src/jni/libmodplug-0.8.8.4/Android.mk"
    update(modplug, modplug.read_bytes().replace(b"LOCAL_CPPFLAGS  :=", b"LOCAL_CPPFLAGS  := -std=c++14"))
    for sub in ("love", "app"):
        path = PROJECT / sub / "build.gradle"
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
    assets = PROJECT / "app/src/embed/assets"
    assets.mkdir(parents=True, exist_ok=True)
    native_dir = PROJECT / "app/src/main/jniLibs" / ABI
    native_dir.mkdir(parents=True, exist_ok=True)
    stage_bridge(source, ndk, native_dir)
    if not lua_only:
        strip = next((ndk / "toolchains/llvm/prebuilt").glob("*/bin/llvm-strip"))
        for name in ("libblack.so", "libblackcore.so"):
            run(strip, "--strip-unneeded", "-o", native_dir / name, WORK / "core" / name)
        notices = build / "black-runtime" / TARGET / "licenses"
        for name in RUNTIME_NOTICES:
            update(assets / "licenses" / name, (notices / name).read_bytes())
    update(assets / "game.love", (build / (NAME + ".love")).read_bytes())
    update(assets / "licenses/LICENSE.MD", (ROOT / "LICENSE.MD").read_bytes())


def assemble(jobs, fetch):
    # Incremental packaging can leave a hole the size of the old game.love
    # in the signed APK. Clean just this private app module, retaining the
    # much larger native engine build and Gradle's dependency cache.
    args = ["./gradlew", "--no-daemon", f"--max-workers={jobs}",
            "-Papp.application_id=" + ID, "-Papp.name=Gen1Recomp HG + Black",
            f"-Papp.version_name={VERSION_NAME}", f"-Papp.version_code={VERSION_CODE}",
            ":app:clean", ":app:assembleEmbedNoRecordDebug"]
    if not fetch:
        args.insert(1, "--offline")
    subprocess.run(args, cwd=PROJECT, check=True)
    [apk] = (PROJECT / "app/build/outputs/apk/embedNoRecord/debug").glob("*.apk")
    return apk


def verify(apk, sdk, build, dest, lua_only=False):
    tools = sdk / "build-tools/36.0.0"
    run(tools / "apksigner", "verify", "--verbose", apk)
    run(tools / "zipalign", "-c", "-P", "16", "4", apk)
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
        if lua_only:
            for name in z.namelist():
                if Path(name).name.startswith(("libblack", "black-core")) or "black-runtime/" in name:
                    raise ValueError(f"Unexpected compatibility runtime in Lua APK: {name}")
        else:
            for name in ("libblack.so", "libblackcore.so"):
                assert z.read(f"lib/{ABI}/{name}")[:5] == b"\x7fELF\x02"
            # The standalone process must not depend on Android Activity services.
            readelf = next((sdk / "ndk" / NDK / "toolchains/llvm/prebuilt").glob("*/bin/llvm-readelf"))
            with tempfile.TemporaryDirectory(dir=WORK) as tmp:
                worker = z.extract(f"lib/{ABI}/libblackcore.so", tmp)
                elf = subprocess.check_output([readelf, "-d", "-l", worker], text=True)
                assert "/system/bin/linker64" in elf and "NOW PIE" in elf
                needed = {line.split("[")[-1].split("]")[0] for line in elf.splitlines() if "(NEEDED)" in line}
                assert needed <= {"libc.so", "libm.so", "libdl.so"} and "libc.so" in needed, needed
        assert not any(n.lower().endswith((".sav", ".nds", ".pk4", ".pk5", ".pgf", ".sdat", ".narc")) for n in z.namelist())
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        shutil.copy2(apk, tmp)
        (Path(tmp) / apk.name).replace(dest)
    print("Signed test APK", dest)


def require_gradle_cache():
    # The wrapper bootstraps Gradle before Gradle can see --offline.
    gradle = Path(os.getenv("GRADLE_USER_HOME") or Path.home() / ".gradle")
    wrapper = ROOT / "mobile/android/gradle/wrapper/gradle-wrapper.properties"
    url = next(line for line in wrapper.read_text().splitlines() if line.startswith("distributionUrl="))
    archive = Path(url).name
    if not any((gradle / "wrapper/dists" / Path(archive).stem).glob(f"*/{archive}.ok")):
        raise SystemExit(f"Gradle distribution {archive} is not cached. Run once with --fetch")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build", type=Path)
    parser.add_argument("--output", type=Path,
                        help="destination .apk file for the verified package")
    parser.add_argument("--lua-only", action="store_true", help="use Lua without building or linking Black libraries")
    parser.add_argument("--jobs", type=int, default=4)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--native-only", action="store_true")
    mode.add_argument("--stage-only", action="store_true")
    parser.add_argument("--fetch", action="store_true", help="allow SDL and Gradle dependency downloads")
    args = parser.parse_args()
    if args.lua_only:
        if args.native_only:
            parser.error("--native-only conflicts with --lua-only")
        # Keep compiled libraries and notices out of incremental Lua builds.
        WORK = WORK.with_name("android-lua")
        PROJECT = WORK / "project"
    suffix = "-Lua" if args.lua_only else ""
    dest = args.output or ROOT / "dist/android" / ("johto-unova" + suffix.lower()) / APK
    home = os.getenv("ANDROID_HOME") or os.getenv("ANDROID_SDK_ROOT")
    if not home:
        parser.error("Set ANDROID_HOME to the Android SDK")
    sdk = Path(home).resolve()
    ndk = sdk / "ndk" / NDK
    build = (args.build or ROOT / "dist" / (NAME + suffix)).resolve()
    required = [ndk / "build/cmake/android.toolchain.cmake"]
    if not args.lua_only:
        required.append(CACHE / "build/host/game.h")
    if not args.native_only:
        required.append(build / (NAME + ".love"))
        if not args.lua_only:
            required.extend(build / "black-runtime" / TARGET / "licenses" / name for name in RUNTIME_NOTICES)
        if not args.stage_only:
            required.append(sdk / "platforms/android-36/android.jar")
            required.extend(sdk / "build-tools/36.0.0" / tool for tool in ("apksigner", "zipalign", "aapt"))
    for path in required:
        if not path.is_file():
            parser.error(f"Missing {path}")
    if not (args.native_only or args.stage_only or args.fetch):
        require_gradle_cache()
    WORK.mkdir(parents=True, exist_ok=True)
    if args.lua_only:
        from ds_lua_package import verify as verify_lua
        verify_lua(build / (NAME + ".love"))
    else:
        native(ndk, args.jobs, sdl_archive(args.fetch))
    if not args.native_only:
        stage(sdk, ndk, build, args.lua_only)
        if not args.stage_only:
            verify(assemble(args.jobs, args.fetch), sdk, build, dest.absolute(), args.lua_only)
