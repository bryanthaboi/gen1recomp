#!/bin/bash
# Build the Linux half of an existing Black build. It uses exactly the
# same generated game and wire protocol as the Mac launcher.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
cache="$root/.build/black-full"
image=black-orb-builder:1
orb() { docker --context orbstack "$@"; }
if ! orb image inspect "$image" >/dev/null 2>&1; then
  archive=SDL3-3.4.18.tar.gz
  mkdir -p "$cache/sdl/downloads"
  if [ ! -f "$cache/sdl/downloads/$archive" ]; then
    curl --fail --location "https://github.com/libsdl-org/SDL/releases/download/release-3.4.18/$archive" -o "$cache/sdl/downloads/$archive"
  fi
  orb build --builder orbstack -f "$root/scripts/heartgold-orb/image/BlackBuild.Dockerfile" \
    -t "$image" "$cache/sdl/downloads"
fi
test -f "$cache/build/host/game.h" || { echo "Generate the Black game module first." >&2; exit 1; }
mkdir -p "$cache/orb-host"
orb run --rm --init --network none --read-only --cap-drop ALL --security-opt no-new-privileges \
  --cpus 5 --memory 6g --pids-limit 256 --tmpfs /tmp:rw,mode=1777,size=1g \
  -v "$cache/build/host:/module:ro" -v "$root/.build/eidos:/eidos:ro" \
  -v "$cache/toolchain/wabt-1.0.37/wasm2c:/wabt:ro" \
  -v "$root/native/black:/client:ro" -v "$root/src/core/game5/native:/wire:ro" \
  -v "$cache/orb-host:/build" "$image" bash -ec '
    set -o pipefail
    mkdir -p obj runtime
    cat > build.ninja << "NINJA"
rule cc
  command = clang -O1 -fsigned-char -DWASM_RT_NONCONFORMING_UNCHECKED_STACK_EXHAUSTION=1 -DWASM_RT_SKIP_SIGNAL_RECOVERY=1 -DWASM_RT_TRAP_HANDLER=host_trap -DEIDOS_DISCORD_APP_ID=\"\" -I/module -I/eidos/host -I/eidos/sdk -I/eidos/install -I/wabt -MMD -MF $out.d -c $in -o $out
  depfile = $out.d
  deps = gcc
rule link
  command = clang $in -L/usr/local/lib -lSDL3 -lm -ldl -pthread -Wl,-rpath,\$$ORIGIN -o $out
NINJA
    objs=()
    for src in /module/game_*.c /module/gl_imports.c /wabt/wasm-rt-{,mem-,exceptions-}impl.c \
      /eidos/host/{main,fiber,par,net,wasi,sdl,sdl_gpu,speech}.c \
      /eidos/install/{picker,location}.c /eidos/sdk/{plat_save,plat_dir,crash_log,discord_ipc}.c; do
      obj="obj/$(basename "$src").o"
      echo "build $obj: cc $src" >>build.ninja
      objs+=("$obj")
    done
    echo "build black-core: link ${objs[*]}" >>build.ninja
    clang -std=c11 -O2 -Wall -Wextra -Werror -fPIC -shared -I/wire /client/client.c -o libblack.so
    ninja -j 4
    cp -L /usr/local/lib/libSDL3.so.0 runtime/
    cp black-core libblack.so runtime/
    ldd runtime/black-core | grep SDL3
  '
