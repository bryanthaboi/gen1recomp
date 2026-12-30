#!/bin/bash
# Runs the HeartGold and touch tests in OrbStack containers side by side and
# prints the failures. The Mac keeps the cores that the containers don't get.
#
# usage: tests.sh [containers, 1 to 6, default 3]
# HG_ORB_CPUS (default 3 here) is for each container, which runs as many tests
# at once. HG_ORB_JOBS counts all jobs of orb.sh, others' too.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
parts=${1:-3} cpus=${HG_ORB_CPUS:-3}
[[ "$parts" =~ ^[1-6]$ ]] || { echo "tests.sh: 1 to 6 containers" >&2; exit 64; }
export HG_ORB_CPUS=$cpus HG_ORB_JOBS=${HG_ORB_JOBS:-6}
work=$(mktemp -d "${TMPDIR:-/tmp}/hgtests.XXXXXX")
trap 'rm -rf "${work:?}"' EXIT

# The guest's side: every test whose number falls to this container.
guest='
part=$1 parts=$2 cpus=$3; export HEARTGOLD_ROM=/rom/heartgold.nds; cd /project
one() {
  name=${1##*/}; name=${name%.lua}; begin=$SECONDS
  if timeout 600 luajit "$1" >"/out/$name.log" 2>&1; then echo "$((SECONDS - begin)) $name" >>/out/passed
  else echo "$1" >>/out/failed; echo "FAIL $1"; grep -v "^[[:space:]]*$" "/out/$name.log" | tail -n 8; fi
}
export -f one
ls tests/gen4/*_test.lua tests/engine/heartgold_*_test.lua tests/engine/*touch*_test.lua | sort -u |
  awk -v part="$part" -v parts="$parts" "NR % parts == part - 1" |
  xargs -P "$cpus" -I{} bash -c "one {}"
[ ! -e /out/failed ]'

for ((part = 1; part <= parts; part++)); do
  "$root/scripts/heartgold-orb/orb.sh" run "tests-$part" -- bash -c "$guest" tests "$part" "$parts" "$cpus" >"$work/$part" 2>&1 &
  pids[part]=$!
  # A run id counts seconds.
  sleep 1
done
code=0 passed=0
for ((part = 1; part <= parts; part++)); do
  wait "${pids[part]}" || code=$?
  grep -v '^run id: ' "$work/$part"
  out="$root/.build/heartgold-orb/$(sed -n 's/^run id: //p' "$work/$part")/out"
  [ ! -f "$out/passed" ] || passed=$((passed + $(grep -c . "$out/passed")))
done
total=$(ls "$root"/tests/gen4/*_test.lua "$root"/tests/engine/heartgold_*_test.lua "$root"/tests/engine/*touch*_test.lua | sort -u | wc -l | tr -d ' ')
echo "$passed of $total suites passed"
[ "$passed" = "$total" ] || exit "$((code ? code : 1))"
