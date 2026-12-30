#!/bin/bash
# Plays phases of the HeartGold or SoulSilver route with every starter at three times of day,
# without LÖVE or a guest (tests/drivers/heartgold_route/headless.lua). A route
# that wins once may still lose with another starter or by night.
#
#   HEARTGOLD_ROM=... route_matrix.sh <new folder> [phase...]
#   HGSS_GAME=soulsilver SOULSILVER_ROM=... route_matrix.sh <new folder> [phase...]
#
# Without phases it plays every leg there is, from New Game on. The folder gets one
# <starter>-<clock> folder each, with a log and the saves in p/. Settings:
#   HEARTGOLD_STARTERS="152 155 158"  HEARTGOLD_CLOCKS="08:00 12:00 21:00"
#   HEARTGOLD_JOBS=3       runs at a time
#   HEARTGOLD_SEED=folder  saves to begin with, copied for each run
set -euo pipefail
cd "$(dirname "$0")/../.."
case "${HGSS_GAME:-heartgold}" in
  heartgold) : "${HEARTGOLD_ROM:?set HEARTGOLD_ROM}" ;;
  soulsilver) : "${SOULSILVER_ROM:?set SOULSILVER_ROM}" ;;
  *) echo "HGSS_GAME must be heartgold or soulsilver" >&2; exit 64 ;;
esac
[ $# -gt 0 ] || { sed -n '6,12s/^# \{0,1\}//p' "scripts/heartgold-orb/route_matrix.sh" >&2; exit 64; }
out=$1; shift
[ ! -e "$out" ] || { echo "route_matrix.sh: $out exists" >&2; exit 64; }
mkdir -p "$out"
out=$(cd "$out" && pwd)
if [ $# = 0 ]; then
  legs=tests/drivers/heartgold_route
  for leg in $(sed -n '/aside=true/d;s/^  {"\([a-z0-9]*\)".*/\1/p' $legs/legs.lua); do
    [ -f "$legs/$leg.lua" ] || continue
    # A leg may go on from a phase before the end of the last one.
    from=$(sed -n "s/^  {\"$leg\".*from=\"\([a-z0-9]*\)\".*/\1/p" $legs/legs.lua)
    while [ -n "$from" ] && [ "${!#}" != "$from" ]; do set -- "${@:1:$#-1}"; done
    line=
    if [ "${HGSS_GAME:-}" = soulsilver ]; then
      line=$(sed -n 's/^-- SoulSilver: //p' "$legs/$leg.lua")
    fi
    read -ra phases <<<"${line:-$(sed -n 's/^-- Phases: //p' "$legs/$leg.lua")}"
    set -- "$@" "${phases[@]}"
  done
fi

run() {
  local dir="$out/$1-${2/:/}" began=$SECONDS result=passed
  mkdir -p "$dir/p"
  [ -z "${HEARTGOLD_SEED:-}" ] || cp -R "$HEARTGOLD_SEED/." "$dir/p/"
  HEARTGOLD_STARTER=$1 HEARTGOLD_CLOCK=$2 HEARTGOLD_PROFILE="$dir/p" HEARTGOLD_ORDERS=1 \
    luajit tests/drivers/heartgold_route/headless.lua "${@:3}" >"$dir/log" 2>&1 || result=FAILED
  echo "$1 at $2: $result after $((SECONDS-began)) s"
  [ $result = passed ] || { tail -n 3 "$dir/log" | sed 's/^/    /'; return 1; }
}
export -f run
export out
for starter in ${HEARTGOLD_STARTERS:-152 155 158}; do
  for clock in ${HEARTGOLD_CLOCKS:-08:00 12:00 21:00}; do printf '%s %s\0' "$starter" "$clock"; done
done | xargs -0 -P "${HEARTGOLD_JOBS:-3}" -I{} bash -c 'read -r s c <<<"$1"; shift; run "$s" "$c" "$@"' _ {} "$@"
