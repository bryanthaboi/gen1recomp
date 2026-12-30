#!/bin/bash
# Plays the HeartGold or SoulSilver story route in the OrbStack guest, one checkpoint per
# LÖVE process. See tests/drivers/heartgold_route.lua for what each phase does.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
legs="$here/../../tests/drivers/heartgold_route"
game=${HGSS_GAME:-heartgold}
case "$game" in
  heartgold) rom=${HEARTGOLD_ROM:-} ;;
  soulsilver) rom=${SOULSILVER_ROM:-} ;;
  *) echo "HGSS_GAME must be heartgold or soulsilver" >&2; exit 64 ;;
esac

# The phases come from the first lines of each leg, and their order from
# legs.lua. lines[] holds what is played one after the other without a break,
# starts[] the phase whose save each of them begins with.
said() { sed -n "s/^-- $2: //p" "$legs/$1.lua"; }
lines=() starts=() asides=() all="" planned="" forest_first="" more=
while IFS='|' read -r leg options; do
  start=$(sed -n 's/.*from="\([a-z0-9]*\)".*/\1/p' <<<"$options")
  if [ -n "$start" ] || [ ${#lines[@]} = 0 ]; then
    lines+=("") starts+=("$start") asides+=("$([[ "$options" != *aside=true* ]] || echo aside)")
  fi
  [ -f "$legs/$leg.lua" ] || { planned+=" $leg"; continue; }
  phases=
  if [ "$game" = soulsilver ]; then phases=$(said "$leg" SoulSilver); fi
  phases=${phases:-$(said "$leg" Phases)} more=$(said "$leg" Aside)
  [ -n "$phases" ] || { echo "route.sh: $leg.lua does not name its phases" >&2; exit 70; }
  lines[${#lines[@]}-1]+=" $phases"
  other=$(said "$leg" "Forest first")
  forest_first+=" ${other:-$([ ${#lines[@]} != 1 ] || echo "$phases")}"
  all+=" $phases${more:+ $more}"
done < <(sed -n 's/^  {"\([a-z0-9]*\)"\(.*\)},$/\1|\2/p' "$legs/legs.lua")
trim() { local words; read -ra words <<<"$*"; echo "${words[*]-}"; }
all=$(trim "$all") forest_first=$(trim "$forest_first") planned=$(trim "$planned")
first=$(trim "${lines[0]}")

fail() { echo "route.sh: $1" >&2; exit 64; }
known() { # <phase>: a single name out of the lists above
  local phase
  for phase in $all; do [ "$1" != "$phase" ] || return 0; done
  return 1
}

usage() {
  cat <<U
route.sh [options] [phase...]
  --starter chikorita|cyndaquil|totodile   default cyndaquil
  --lyra                  play as Lyra
  --dual                  both screens
  --forest-first          visit Ilex Forest before the Gym
  --clock HH:MM           time of day (default: the real one)
  --kurt-cancel           keep the Apricorns when Kurt asks for them
  --kurt-none             have none when he asks
  --from RUN-ID PHASE     carry on from the save an earlier run kept after PHASE
  --bg                    run in the background and print the run id
  --headless              no guest and no window: the same driver, scripts, battles
                          and saves in plain LuaJIT, in seconds. For finding mistakes
                          first. It draws and plays nothing, so it proves no picture.

Default route, or its remaining phases after PHASE:
  $first
To carry on from one of its saves instead, name the phases:
$(for i in "${!lines[@]}"; do [ -z "${starts[$i]}" ] || [ -z "${lines[$i]}" ] || echo "  --from RUN-ID ${starts[$i]}${lines[$i]}"; done)
To approach the tree from Violet without a bottle:
  --from RUN-ID back violet
The night Pokémon of the field checks need --clock 21:00.
Not written yet: $planned
Set HEARTGOLD_ROM or use HGSS_GAME=soulsilver with SOULSILVER_ROM.
Saves, their SHA-256 sums and screenshots stay in .build/$game-orb/<run-id>/out.
--headless leaves its saves in .build/$game-route/<name>.
U
}

starter=155 name=cyndaquil order="$first" from='' after='' mode=run earlier='' settings=()
while [ $# -gt 0 ]; do
  case "$1" in
    --starter)
      name=${2:-}
      case "$name" in chikorita) starter=152 ;; cyndaquil) starter=155 ;; totodile) starter=158 ;; *) usage >&2; exit 64 ;; esac
      shift ;;
    --lyra) settings+=(HEARTGOLD_LYRA=1) ;;
    --dual) settings+=(HEARTGOLD_DUAL=1) ;;
    --forest-first) order="$forest_first" ;;
    --clock) [[ "${2:-}" =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]] || fail "--clock takes 00:00 to 23:59, not '${2:-}'"; settings+=("HEARTGOLD_CLOCK=$2"); shift ;;
    --kurt-cancel) settings+=(HEARTGOLD_KURT=cancel) ;;
    --kurt-none) settings+=(HEARTGOLD_KURT=none) ;;
    --from) [ $# -ge 3 ] || fail "--from takes a run id and a phase"; from=$2 after=$3 earlier=1; shift 2 ;;
    --bg) mode=start ;;
    --headless) mode=headless ;;
    -h | --help) usage; exit ;;
    -*) usage >&2; exit 64 ;;
    *) break ;;
  esac
  shift
done
# Check every name before a job starts or a save is copied: they become paths.
phases=("$@")
for phase in "$@"; do
  known "$phase" && continue
  [[ ! "$phase" =~ ^[a-z0-9]+$ || " $planned " != *" $phase "* ]] || fail "the leg '$phase' is not written yet"
  fail "no phase called '$phase'. Options go before the phases, which are: $all"
done
if [ -n "$earlier" ]; then
  [[ "$from" =~ ^[a-z0-9][a-z0-9-]*$ ]] || fail "'$from' is not a run id; they use a-z, 0-9 and -"
  known "$after" || fail "no phase called '$after' to carry on from. There are: $all"
  [ -d "$here/../../.build/$game-orb/$from/out/saves/$after" ] || fail "run $from kept no save after $after"
fi
if [ $# = 0 ]; then
  rest=" $order "
  if [ -n "$after" ]; then
    for i in "${!lines[@]}"; do
      if [ "$i" != 0 ] && [[ "${lines[$i]} " == *" $after "* ]]; then rest="${lines[$i]} "; fi
    done
    if [[ "$rest" != *" $after "* ]]; then
      [[ " $forest_first " != *" $after "* ]] || fail "$after is only part of --forest-first"
      fail "nothing comes after $after"
    fi
    rest=${rest#*" $after "}
    # At the end of a line the story goes on with the one that starts there.
    if [ -z "${rest// /}" ]; then
      for i in "${!lines[@]}"; do
        if [ "${starts[$i]}" = "$after" ] && [ -z "${asides[$i]}" ]; then rest="${lines[$i]}"; fi
      done
    fi
  fi
  read -ra phases <<<"$rest"
fi
[ "${#phases[@]}" -gt 0 ] || fail "nothing comes after $after"
seen=" $after "
for phase in "${phases[@]}"; do
  [[ "$seen" != *" $phase "* ]] || fail "duplicate checkpoint '$phase'"
  seen+="$phase "
done
if [ -n "$after" ]; then
  job="$here/../../.build/$game-orb/$from"
  seed="$job/out/saves/$after"
  [ ! -L "$seed" ] && [ -z "$(find "$seed" -type l -print -quit)" ] || fail "link in checkpoint $after"
  if [ -f "$job/job.txt" ]; then
    grep -Fxq 'exit=0' "$job/job.txt" || fail "run $from did not finish successfully"
  fi
  if [ -f "$seed.sha256" ]; then
    # Compare every relative path, including options, instead of checking only
    # the files a manifest names. Never execute commands in a job receipt.
    (cd "$seed" && find . -type f -print0 | xargs -0 shasum -a 256 | LC_ALL=C sort) |
      cmp -s - <(LC_ALL=C sort "$seed.sha256") || fail "checkpoint $after does not match its manifest"
  elif [ -f "$job/job.txt" ] || [ "$after" != south ]; then
    fail "missing manifest for checkpoint $after"
  else
    echo "Using an imported Route 33 save without a manifest" >&2
  fi
fi
if [ "$mode" = headless ]; then
  cd "$here/../.."
  [ -r "$rom" ] || fail "set HEARTGOLD_ROM or SOULSILVER_ROM for $game"
  profile=".build/$game-route/$name-$(date +%m%d-%H%M%S)-$$"
  mkdir -p .build/$game-route
  mkdir "$profile"
  if [ -n "$after" ]; then
    settings+=(HEARTGOLD_OLDER_SAVE=1)
    cp -r ".build/$game-orb/$from/out/saves/$after/." "$profile/"
  fi
  echo "saves: $profile"
  exec env "HEARTGOLD_STARTER=$starter" ${settings[@]+"${settings[@]}"} "HEARTGOLD_PROFILE=$profile" \
    luajit tests/drivers/heartgold_route/headless.lua "${phases[@]}"
fi
command=(env "HEARTGOLD_STARTER=$starter" ${settings[@]+"${settings[@]}"} scripts/heartgold-orb/route_guest.sh)
[ -z "$after" ] || command+=(--after "$after")
HG_ORB_GAME="$game" HG_ORB_FROM="$from" "$here/orb.sh" "$mode" "route-$name" -- "${command[@]}" "${phases[@]}"
