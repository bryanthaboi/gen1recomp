#!/bin/bash
# Tests orb.sh with a stand-in for docker, and the arguments of route.sh with
# stand-ins for orb.sh and luajit. Starts no container and needs no ROM.
#
# usage: selftest.sh [orb.sh to test] [route.sh to test]
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
script=${1:-$here/orb.sh} route_script=${2:-$here/route.sh}
work=$(mktemp -d /tmp/hgorb-selftest.XXXXXX)
trap 'rm -rf "${work:?}"' EXIT
repo="$work/repo" state="$work/state"
mkdir -p "$repo/scripts/heartgold-orb" "$state" "$work/bin"
cp "$script" "$repo/scripts/heartgold-orb/orb.sh"
cp "$here/source_copy.py" "$repo/scripts/heartgold-orb/"
printf '.build\n' >"$repo/.gitignore"
echo hello >"$repo/a file.txt"; echo secret >"$repo/game.nds"
git -C "$repo" init -q
echo rom >"$work/rom.nds"
unset HG_ORB_GAME HGSS_GAME
export HG_ORB_JOBS=1 HEARTGOLD_ROM="$work/rom.nds" STATE="$state" PATH="$work/bin:$PATH"

# Each container is a folder named by its ID, with its name, status and label.
cat >"$work/bin/docker" <<'D'
#!/bin/bash
echo "$*" >>"$STATE/calls"
[ "$1 $2" = "--context orbstack" ] || exit 99
shift 2
look() { for c in "$STATE"/c*/; do [ -d "$c" ] && { [ "$(cat "$c/name")" = "$1" ] || [ "$(basename "$c")" = "$1" ]; } && { basename "$c"; return; }; done; return 1; }
last=${*: -1}
case "$1" in
  image) echo sha256:stub ;;
  build) ;;
  create) [ ! -e "$STATE/fail-create" ] || exit 125
    c=c$RANDOM$RANDOM; mkdir "$STATE/$c"; echo created >"$STATE/$c/status"; echo 1 >"$STATE/$c/label"
    while [ "$1" != --name ]; do shift; done; echo "$2" >"$STATE/$c/name"; echo "$last" >"$STATE/$c/cmd"; echo "$c" ;;
  start) c=$(look "$last") || exit 1
    [ ! -e "$STATE/fail-start" ] || exit 126
    echo running >"$STATE/$c/status"
    if [ "$2" = -a ]; then bash -c "$(cat "$STATE/$c/cmd")"; code=$?; echo exited >"$STATE/$c/status"; exit $code; fi ;;
  inspect) c=$(look "$last") || exit 1
    case "$*" in *.Id*) echo "$c /$(cat "$STATE/$c/name") $(cat "$STATE/$c/label")" ;; *) echo "$(cat "$STATE/$c/status") 0" ;; esac ;;
  ps) [ ! -e "$STATE/fail-ps" ] || exit 1
    for c in "$STATE"/c*/; do [ -d "$c" ] || continue; case "$*" in *"status=$(cat "$c/status")"*) cat "$c/name" ;; esac; done ;;
  rm) c=$(look "$last") || { echo "No such container: $last" >&2; exit 1; }; rm -r "${STATE:?}/$c" ;;
  stop) c=$(look "$last") || exit 1; echo exited >"$STATE/$c/status" ;;
  logs) echo log ;;
  *) exit 98 ;;
esac
D
chmod +x "$work/bin/docker"

orb="$repo/scripts/heartgold-orb/orb.sh" jobs="$repo/.build/heartgold-orb" failed=0
is() { if [ "$2" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: expected '$3', got '$2'"; failed=1; fi; }
code() { "$@" >"$work/said" 2>&1; echo $?; }
count() { ls -d "$state"/c*/ 2>/dev/null | wc -l | tr -d ' '; }
copies() { ls -d "$jobs"/*/project 2>/dev/null | wc -l | tr -d ' '; }

is "exit code passes through" "$(code "$orb" run a -- 'exit 7')" 7
is "a finished run leaves no container or copy" "$(count) $(copies)" "0 0"
is "the record names the source" "$(grep -c '^source_sha256=[0-9a-f]\{64\}$' "$jobs"/a-*/job.txt)" 1
is "the record has the exit code" "$(grep '^exit=' "$jobs"/a-*/job.txt)" exit=7

first=$("$orb" start bg -- true)
is "the copy leaves games out" "$(ls "$jobs/$first/project" | tr '\n' ' ')" "a file.txt scripts "
for try in "start b -- true" "run b -- true" check build clean; do
  is "second job refused: $try" "$(code "$orb" $try)" 75
done
is "the refusal names the job" "$(grep -c "busy: $first is running" "$work/said")" 1
is "refused jobs make no container" "$(count)" 1
is "status says busy" "$("$orb" status | head -1)" "busy: $first"
is "a running job is not cleaned" "$(code "$orb" clean "$first")" 64
is "stop works" "$(code "$orb" stop "$first")" 0
is "clean removes one job" "$(code "$orb" clean "$first") $(count) $(copies)" "0 0 0"
is "status says idle" "$("$orb" status | head -1)" idle

"$orb" run fg -- 'sleep 2' >/dev/null 2>&1 & sleep 1
is "refused during a foreground job" "$(code "$orb" start b -- true)" 75
wait
is "accepted when it has ended" "$(code "$orb" run b -- true)" 0

touch "$state/fail-create"; is "failed create reports it" "$(code "$orb" start b -- true)" 125; rm "$state/fail-create"
is "failed create leaves nothing" "$(count) $(copies)" "0 0"
touch "$state/fail-start"; is "failed start reports it" "$(code "$orb" start b -- true)" 126; rm "$state/fail-start"
is "failed start leaves nothing" "$(count) $(copies)" "0 0"
touch "$state/fail-ps"; is "no answer from OrbStack is not idle" "$(code "$orb" start b -- true)" 64; rm "$state/fail-ps"

# Killed outright: the lock goes, the running container still keeps others out.
"$orb" run dead -- 'sleep 3' >/dev/null 2>&1 & pid=$!; sleep 1.2; kill -KILL "$pid"; wait "$pid" 2>/dev/null
is "still refused after the script is killed" "$(code "$orb" start b -- true)" 75
sleep 2.5
is "clean clears what it left" "$(code "$orb" clean) $(count) $(copies)" "0 0 0"

# Saving the script during a job must not change what the job does. Bash would
# carry on at its old place in the longer file, so grow it by its last line,
# which would then run again.
cp "$orb" "$work/orb.keep"; : >"$state/calls"
"$orb" run edit -- 'sleep 2' >"$work/said" 2>&1 & pid=$!; sleep 1
{ printf "#%*s\n" $(($(tail -1 "$work/orb.keep" | wc -c) - 2)) x; cat "$work/orb.keep"; } >"$orb"
wait "$pid"; is "saving the script mid-job keeps the exit code" $? 0
is "saving the script mid-job runs nothing twice" "$(grep -c ' create ' "$state/calls")" 1
is "saving the script mid-job adds no errors" "$(grep -vc '^run id: ' "$work/said")" 0
is "containers are only removed by ID" "$(grep -c ' rm .*c[0-9]*$' "$state/calls") $(grep ' rm ' "$state/calls" | grep -vc ' c[0-9]*$')" "1 0"
cat "$work/orb.keep" >"$orb"

mkdir "$state/c1"; echo mosquitto >"$state/c1/name"; echo exited >"$state/c1/status"; echo '<no value>' >"$state/c1/label"
for try in "stop mosquitto" "logs mosquitto" "clean mosquitto" "exec mosquitto -- true"; do is "refuses other containers: $try" "$(code "$orb" $try)" 64; done
code "$orb" clean >/dev/null; is "clean leaves other containers" "$(count)" 1

# Two side by side.
one=$(HG_ORB_JOBS=2 "$orb" start one -- true)
is "there is room for a second job" "$(HG_ORB_JOBS=2 code "$orb" start two -- true)" 0
is "a third is refused" "$(HG_ORB_JOBS=2 code "$orb" start three -- true)" 75
is "clean waits for all of them" "$(HG_ORB_JOBS=2 code "$orb" clean)" 75
code "$orb" stop "$one" >/dev/null
is "status names the one left" "$(HG_ORB_JOBS=2 "$orb" status | head -1 | cut -d- -f1)" "1 of 2 running: two"
code "$orb" stop "$(HG_ORB_JOBS=2 "$orb" status | sed -n '1s/.*: //p')" >/dev/null
HG_ORB_JOBS=2 "$orb" run fg1 -- 'sleep 2' >/dev/null 2>&1 & HG_ORB_JOBS=2 "$orb" run fg2 -- 'sleep 2' >/dev/null 2>&1 & sleep 1
is "two foreground jobs fill it" "$(HG_ORB_JOBS=2 code "$orb" start b -- true) $(count)" "75 5"
wait
is "clean clears both" "$(code "$orb" clean) $(copies)" "0 0"
is "no jobs at all is refused" "$(HG_ORB_JOBS=0 code "$orb" start b -- true)" 64

is "an unknown run to carry on from is refused" "$(HG_ORB_FROM=nothing-1 code "$orb" start b -- true)" 64
is "a path to carry on from is refused" "$(HG_ORB_FROM=../a code "$orb" start b -- true)" 64
from=$(basename "$(ls -d "$jobs"/a-*)"); : >"$state/calls"
is "carrying on from a run works" "$(HG_ORB_FROM=$from code "$orb" run c -- true) $(cat "$jobs"/c-*/job.txt | grep -c "^from=$from$")" "0 1"
is "its output is read-only" "$(grep -c -- "-v $jobs/$from/out:/in:ro " "$state/calls")" 1
is "0 CPUs refused" "$(HG_ORB_CPUS=0 code "$orb" start b -- true)" 64
is "unlimited memory refused" "$(HG_ORB_MEMORY=0 code "$orb" start b -- true)" 64
is "no time limit refused" "$(HG_ORB_LIMIT=0 code "$orb" start b -- true)" 64

echo silver >"$work/ss.nds"
export SOULSILVER_ROM="$work/ss.nds"
is "SoulSilver request uses its own cartridge" "$(HG_ORB_GAME=soulsilver code "$orb" run silver -- true)" 0
is "SoulSilver guest gets the correct read-only ROM" "$(grep -c -- "-v $work/ss.nds:/rom/heartgold.nds:ro .*HGSS_GAME=soulsilver" "$state/calls")" 1
is "SoulSilver keeps a separate run record" "$(grep -c '^exit=0' "$repo"/.build/soulsilver-orb/ss-silver-*/job.txt)" 1

# route.sh: a wrong argument must stop it before any job, copy or new folder.
tree="$work/route tree" ran="$work/ran"
route="$tree/scripts/heartgold-orb/route.sh"
mkdir -p "$tree/scripts/heartgold-orb" "$tree/tests/drivers/heartgold_route" "$tree/.build/heartgold-orb/run-1/out/saves/"{south,egg,refused,goldenrod,whitney,homeward}
cp "$route_script" "$route"
# It reads the phases from these. Legs written later would change the answers.
for leg in legs start azalea goldenrod field; do
  cp "$here/../../tests/drivers/heartgold_route/$leg.lua" "$tree/tests/drivers/heartgold_route/"
done
echo save >"$tree/.build/heartgold-orb/run-1/out/saves/south/slot2.lua"
for phase in refused goldenrod whitney homeward; do
  (cd "$tree/.build/heartgold-orb/run-1/out/saves/$phase" && touch options.lua && shasum -a 256 ./options.lua >"../$phase.sha256")
done
mkdir -p "$tree/.build/heartgold-orb/run-1/out/secret"
printf '#!/bin/bash\necho "from=$HG_ORB_FROM $*" >>"%s"\n' "$ran" >"$tree/scripts/heartgold-orb/orb.sh"
printf '#!/bin/bash\necho "older=${HEARTGOLD_OLDER_SAVE:-} clock=${HEARTGOLD_CLOCK:-} saves=$(ls "$HEARTGOLD_PROFILE" | tr "\\n" " ")$*" >>"%s"\n' "$ran" >"$work/bin/luajit"
chmod +x "$tree/scripts/heartgold-orb/orb.sh" "$work/bin/luajit"
refuses() { # <what> <word the message must have> <argument>...
  local what=$1 word=$2 mode codes=''
  shift 2
  for mode in "" --bg --headless; do
    codes="$codes$(code "$route" ${mode:+"$mode"} "$@") $(grep -c -- "$word" "$work/said") "
  done
  is "route.sh refuses $what" "$codes$(ls -d "$ran" "$tree/.build/heartgold-route" 2>/dev/null)" "64 1 64 1 64 1 "
  rm -rf "$ran" "${tree:?}/.build/heartgold-route"
}
for clock in 24:00 25:30 29:59 23:60 7:30 07:5 0730 -1:00 "07:30 " ""; do refuses "the clock '$clock'" "00:00 to 23:59" --clock "$clock"; done
refuses "a missing clock" "00:00 to 23:59" --clock
for id in ../run-1 run-1/out run-1/../run-1 /tmp . "" -run-1 "run 1" $'run-1\n..'; do refuses "the run id '${id//$'\n'/ and a new line}'" "not a run id" --from "$id" south; done
refuses "a run that isn't there" "kept no save" --from run-2 south
refuses "a phase that run never saved" "kept no save" --from run-1 rescue
for phase in ../secret south/ south/../south . "" "south return" SOUTH nowhere; do
  refuses "to carry on after '$phase'" "to carry on from" --from run-1 "$phase"
  refuses "to carry on after '$phase' with phases named" "to carry on from" --from run-1 "$phase" azalea
  refuses "to play '$phase'" "no phase called" gym "$phase"
done
refuses "an option after the phases" "Options go before" gym --lyra
refuses "--from without a phase" "a run id and a phase" --from run-1
refuses "to go on after the last phase" "nothing comes after" --from run-1 egg
refuses "field checks without opting in" "nothing comes after" --from run-1 homeward
refuses "a forest-first phase in the other order" "only part of --forest-first" --from run-1 refused

refuses "a duplicate checkpoint" "duplicate checkpoint" gym south gym
refuses "overwriting the seed" "duplicate checkpoint" --from run-1 south south
plays() { # <what> <expected> <argument>...
  local what=$1 want=$2 got
  shift 2
  got="$(code "$route" "$@") $(cat "$ran" 2>/dev/null)"
  is "route.sh plays $what" "${got//$tree\//}" "0 $want"
  rm -rf "$ran" "${tree:?}/.build/heartgold-route"
}
guest="scripts/heartgold-orb/route_guest.sh"
last="tree forest daycare goldenrod back egg"
middle="azalea kurt well rescue webs hive rival bird cut $last"
forest="azalea kurt well rescue rival bird cut refused webs hive $last"
plays "everything" "from= run route-cyndaquil -- env HEARTGOLD_STARTER=155 $guest gym south return $middle"
plays "the forest first" "from= start route-chikorita -- env HEARTGOLD_STARTER=152 $guest gym south return $forest" --starter chikorita --forest-first --bg
plays "with every setting" "from= run route-totodile -- env HEARTGOLD_STARTER=158 HEARTGOLD_LYRA=1 HEARTGOLD_DUAL=1 HEARTGOLD_CLOCK=21:00 HEARTGOLD_KURT=none $guest gym south return $middle" \
  --starter totodile --lyra --dual --clock 21:00 --kurt-none
for clock in 00:00 09:05 19:59 20:00 23:59; do plays "at $clock" "from= run route-cyndaquil -- env HEARTGOLD_STARTER=155 HEARTGOLD_CLOCK=$clock $guest gym" --clock "$clock" gym; done
plays "on from a run" "from=run-1 run route-cyndaquil -- env HEARTGOLD_STARTER=155 $guest --after south return $middle" --from run-1 south
plays "on from an older save with its phases named" "from=run-1 run route-cyndaquil -- env HEARTGOLD_STARTER=155 $guest --after south $middle" --from run-1 south $middle
plays "on after the refused Cut" "from=run-1 run route-cyndaquil -- env HEARTGOLD_STARTER=155 $guest --after refused webs hive $last" --forest-first --from run-1 refused
plays "the refused Cut by name" "from= run route-cyndaquil -- env HEARTGOLD_STARTER=155 $guest refused" refused
plays "the old way home" "from=run-1 run route-cyndaquil -- env HEARTGOLD_STARTER=155 $guest --after goldenrod back egg" --from run-1 goldenrod
plays "north" "from=run-1 run route-cyndaquil -- env HEARTGOLD_STARTER=155 $guest --after goldenrod radio whitney plain bottle" --from run-1 goldenrod radio whitney plain bottle
plays "after Whitney refuses" "from=run-1 run route-cyndaquil -- env HEARTGOLD_STARTER=155 $guest --after whitney plain bottle park sudowoodo junction ecruteak burned beasts theater candles fog homeward" --from run-1 whitney
field="ride dismount tune smash wooper surf ashore coast"
plays "field checks" "from=run-1 run route-cyndaquil -- env HEARTGOLD_STARTER=155 HEARTGOLD_CLOCK=21:00 $guest --after homeward $field" --clock 21:00 --from run-1 homeward $field
plays "without the guest" "older= clock=08:09 saves=tests/drivers/heartgold_route/headless.lua gym south" --headless --clock 08:09 gym south
plays "on without the guest" "older=1 clock= saves=slot2.lua tests/drivers/heartgold_route/headless.lua azalea" --headless --from run-1 south azalea
echo changed >"$tree/.build/heartgold-orb/run-1/out/saves/refused/options.lua"
refuses "a modified checkpoint" "does not match" --from run-1 refused webs
for leg in kimono hooh lugia; do
  cp "$here/../../tests/drivers/heartgold_route/$leg.lua" "$tree/tests/drivers/heartgold_route/"
done
is "SoulSilver ceremony at the islands" "$(HGSS_GAME=soulsilver "$route" --help | grep -c 'sisters islands tidalbell lugia eastward')" 1
is "HeartGold ceremony at the tower" "$("$route" --help | grep -c 'sisters belltower dance hooh eastward')" 1
exit $failed
