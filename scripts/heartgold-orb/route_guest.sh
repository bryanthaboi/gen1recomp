#!/bin/bash
# Guest side of route.sh. Plays the given phases of tests/drivers/heartgold_route.lua,
# each in a LÖVE process of its own, and keeps the profile after each one in
# /out/saves/<phase>. A phase must leave every save already there as it was.
#
# usage: route_guest.sh [--after PHASE] PHASE...
set -euo pipefail
game=${HGSS_GAME:-heartgold}
case "$game" in
  heartgold) rom=${HEARTGOLD_ROM:-} ;;
  soulsilver) rom=${SOULSILVER_ROM:-} ;;
  *) exit 64 ;;
esac
if [ "$(uname -s)" != Linux ] || [ ! -r "$rom" ] || [ ! -d /out ]; then
  echo "route_guest.sh: only runs inside the OrbStack guest; use route.sh" >&2
  exit 64
fi
after=''
if [ "${1:-}" = --after ]; then after=$2; shift 2; fi
[ $# -gt 0 ] || { echo "route_guest.sh: no phases" >&2; exit 64; }

cd /project
export POKEPORT_IDENTITY=heartgold-test-orb-route
profile="$HOME/.local/share/love/$POKEPORT_IDENTITY"
echo "== import"
POKEPORT_IMPORT_ONLY=1 POKEPORT_IMPORT_ROM="$rom" timeout -k 10 300 love . --game="$game"
if [ -n "$after" ]; then
  export HEARTGOLD_OLDER_SAVE=1
  [ -d "/in/saves/$after" ] || { echo "route_guest.sh: no saves after phase $after in the earlier run" >&2; exit 64; }
  cp -r "/in/saves/$after/." "$profile/"
  mkdir -p /out/saves
  mkdir "/out/saves/$after"
  cp -r "/in/saves/$after/." "/out/saves/$after/"
  echo "== carrying on after $after"
fi

# Only the first Continue may move an existing save. Keep each name paired
# with its own digest, even when two slots have the same contents.
saves() {
  (cd "$profile" && find . -path ./data -prune -o -name '*.lua' ! -name options.lua -type f -print0 |
    xargs -0 -r sha256sum | sort)
}

export POKEPORT_DRIVER=tests/drivers/heartgold_route.lua POKEPORT_SPEED="${POKEPORT_SPEED:-50}"
export HEARTGOLD_CAPTURES=/out/shots
mkdir -p "$HEARTGOLD_CAPTURES"
for phase in "$@"; do
  echo "== phase $phase"
  mkdir -p /out/saves
  mkdir "/out/saves/$phase"
  before=$(saves)
  if [ "$phase" = south ]; then
    before=$(printf '%s\n' "$before" | sed "s|  \./save_${game}\.lua$|  ./saves/$game/slot1.lua|" | sort)
  fi
  began=$SECONDS
  HEARTGOLD_PHASE="$phase" timeout -k 10 "${HG_PHASE_LIMIT:-900}" love . --game="$game" || { echo "FAIL $phase (exit $?)"; exit 1; }
  after_saves=$(saves)
  lost=$(comm -23 <(printf '%s\n' "$before") <(printf '%s\n' "$after_saves"))
  [ -z "$lost" ] || { echo "FAIL $phase changed an earlier save: $lost"; exit 1; }
  (cd "$profile" && find . -path ./data -prune -o -name '*.lua' -type f -print0 | xargs -0 cp --parents -t "/out/saves/$phase")
  (cd "/out/saves/$phase" && find . -type f | sort | xargs sha256sum) >"/out/saves/$phase.sha256"
  echo "PASS $phase ($((SECONDS - began)) s)"
  unset HEARTGOLD_OLDER_SAVE # only the first Continue meets an older save
done
