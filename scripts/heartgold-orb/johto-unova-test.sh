#!/bin/bash
# Run a combined release against disposable copies of both games' checkpoints.
# Usage: HEARTGOLD_ROM=... BLACK_ROM=... bash scripts/heartgold-orb/johto-unova-test.sh \
#        <build folder> <linux-arm64 runtime> <HG .lua slot> <Black .sav>
# JOHTO_TEST_MODS=1 also walks one tile south in both games. Use the Fog
# Badge checkpoint facing Morty and the Move Family checkpoint.
set -euo pipefail
if [[ ${1:-} == --guest ]]; then
  [[ -f /.dockerenv && "$POKEPORT_IDENTITY" == black-test-johto-orb ]]
  app=/game/Johto-Unova.love
  data="$HOME/.local/share/love/$POKEPORT_IDENTITY"
  mkdir -p "$data/saves/heartgold"
  cp /in/heartgold.lua "$data/saves/heartgold/slot1.lua"
  cp /in/black.sav /tmp/black.sav
  if [[ ${JOHTO_TEST_MODS:-0} == 1 ]]; then
    journal="$data/mods/example_ds_journal"
    mkdir -p "$journal"
    cp /in/journal/{manifest.json,main.lua} "$journal/"
  fi
  export BLACK_TEST_SAVE=/tmp/black.sav
  for version in heartgold black; do
    echo "Importing $version"
    if [[ $version == black && ${JOHTO_TEST_PICKER:-0} == 1 ]]; then
      # Use the APK's library names and a delivered SAF pick. The guest
      # can use either a Linux worker or the Bionic guest_worker target.
      export POKEPORT_ANDROID_LIB_DIR=/tmp/lib
      mkdir "$POKEPORT_ANDROID_LIB_DIR"
      cp /game/black-runtime/linux-arm64/black-core /tmp/lib/libblackcore.so
      cp /game/black-runtime/linux-arm64/libblack.so /tmp/lib/
      if [[ -f /game/black-runtime/linux-arm64/libSDL3.so.0 ]]; then
        cp /game/black-runtime/linux-arm64/libSDL3.so.0 /tmp/lib/
      fi
      cp /rom/black.nds "$data/picked_rom.gb"
      continue
    fi
    POKEPORT_IMPORT_ONLY=1 POKEPORT_IMPORT_ROM="/rom/$version.nds" \
      love "$app" --game="$version"
  done
  # A launcher handoff starts the interactive UI under the ordinary driver.
  # With no handoff the test driver would skip straight to a game.
  printf 'return {tab="heartgold"}\n' > "$data/relaunch_to_launcher.txt"
  export POKEPORT_DRIVER=/drivers/johto_unova.lua
  love "$app" --launcher --game=heartgold
  grep -qx complete "$data/combined-test.txt"
  cmp /in/black.sav /tmp/black.sav
  echo "Combined launcher and save isolation passed"
  exit
fi

[[ $# == 4 && -f "$1/Johto-Unova.love" && -x "$2/black-core" && -f "$2/libblack.so" ]]
[[ -f "${HEARTGOLD_ROM:?Set HEARTGOLD_ROM}" && -f "${BLACK_ROM:?Set BLACK_ROM}" ]]
[[ -f "$3" && -f "$4" && $(stat -f %z "$4") == 524288 ]]
root=$(cd "$(dirname "$0")/../.." && pwd)
abspath() { printf '%s/%s\n' "$(cd "$(dirname "$1")" && pwd)" "$(basename "$1")"; }
mod_args=(-e JOHTO_TEST_MODS="${JOHTO_TEST_MODS:-0}")
if [[ ${JOHTO_TEST_MODS:-0} == 1 ]]; then
  journal="$root/mods/examples/example_ds_journal"
  [[ -f "$journal/manifest.json" && -f "$journal/main.lua" ]]
  mod_args+=(-v "$journal:/in/journal:ro")
fi
exec docker --context orbstack run --pull=never --init --rm --network none \
  --read-only --cap-drop ALL --security-opt no-new-privileges --pids-limit 256 \
  --cpus 2 --memory 3g --memory-swap 3g --shm-size 256m \
  --tmpfs /tmp:rw,exec,mode=1777,size=1g \
  --tmpfs /home/ubuntu:rw,exec,uid=1000,gid=1000,size=1500m \
  -e HG_JOB_LIMIT=180 -e SDL_AUDIODRIVER=dummy -e ALSOFT_DRIVERS=null \
  -e JOHTO_TEST_PICKER="${JOHTO_TEST_PICKER:-0}" \
  "${mod_args[@]}" \
  -e POKEPORT_IDENTITY=black-test-johto-orb -e POKEPORT_BACKGROUND=1 \
  -v "$root/scripts/heartgold-orb:/scripts:ro" -v "$root/tests/drivers:/drivers:ro" \
  -v "$(abspath "$1/Johto-Unova.love"):/game/Johto-Unova.love:ro" \
  -v "$(cd "$2" && pwd):/game/black-runtime/linux-arm64:ro" \
  -v "$(abspath "$HEARTGOLD_ROM"):/rom/heartgold.nds:ro" \
  -v "$(abspath "$BLACK_ROM"):/rom/black.nds:ro" \
  -v "$(abspath "$3"):/in/heartgold.lua:ro" -v "$(abspath "$4"):/in/black.sav:ro" \
  --entrypoint /scripts/image/hg-entry heartgold-orb:1 bash /scripts/johto-unova-test.sh --guest
