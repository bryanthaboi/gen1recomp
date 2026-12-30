#!/bin/bash
# Runs HeartGold tests in an OrbStack container with its own display, so
# nothing opens on the Mac. A few jobs run side by side. See usage().
#
# Bash reads a script while it runs. Everything here is in functions, and the
# last line calls main and exits, so saving this file cannot disturb a job.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
here="$root/scripts/heartgold-orb"
image=heartgold-orb:1
label=com.gen4recomp.heartgold-orb
jobs="$root/.build/heartgold-orb"
most=${HG_ORB_JOBS:-4}
rom=${HEARTGOLD_ROM:-$HOME/Downloads/Pokemon - HeartGold Version (USA).nds}
if [ "${HG_ORB_GAME:-}" = black ]; then
  # Independent input and output roots keep Black and HG batches from
  # sharing a lock, a cleanup scope, or a cartridge.
  label=com.gen4recomp.black-orb
  jobs="$root/.build/black-orb"
  rom=${BLACK_ROM:-}
elif [ "${HG_ORB_GAME:-}" = soulsilver ]; then
  label=com.gen4recomp.soulsilver-orb
  jobs="$root/.build/soulsilver-orb"
  rom=${SOULSILVER_ROM:-}
fi
id='' cid=''
unset DOCKER_HOST DOCKER_CONTEXT
orb() { docker --context orbstack "$@" 9>&-; }
die() { echo "orb.sh: $*" >&2; exit 64; }
busy() { echo "orb.sh: busy: $*. Nothing was started." >&2; exit 75; }

usage() {
  cat <<'U'
scripts/heartgold-orb/orb.sh
  build                    make or update the guest image
  check                    prove the guest and both engines work
  run <name> -- <cmd>      run a job here; its exit code passes through
  start <name> -- <cmd>    run a job in the background; prints its run id
  exec <run-id> -- <cmd>   run a command inside a job that is running
  status [run-id]          say whether the runner is idle, and list jobs
  logs <run-id>            print a job's log
  stop <run-id>            stop one job
  clean [run-id]           remove the container and source copy of one
                           finished job, or of all of them

Up to HG_ORB_JOBS jobs run side by side: 4, or 1 to 6. check, run and start
exit with 75 while there is no room, build and clean while any job is active.

Guest: /project (source copy, read-only), /rom/heartgold.nds (read-only),
/out (.build/heartgold-orb/<run-id>/out, private). HOME is thrown away.
Commands in the guest: hg-driver, hg-melonds, hg-shot, love, luajit, melonDS,
xdotool, python3. HG_ORB_CPUS, HG_ORB_MEMORY and HG_ORB_LIMIT change the
limits: 2 CPUs, 3g and 7200 seconds (300 for check). A job that reaches its
time limit ends with 124 or 137. HG_ORB_FROM=<run-id> shows the job the
output of an earlier one at /in, read-only, so it can carry on from there.
.build/heartgold-orb/<run-id>/job.txt records the source, image and ROM used.
HG_ORB_GAME=soulsilver selects SOULSILVER_ROM and .build/soulsilver-orb/.
HG_ORB_GAME=black selects BLACK_ROM and .build/black-orb/ instead.
Set BLACK_ORB_ARCHIVE to check a current packaged game instead of /project.
U
}

# Finds this script's container for a run id and sets cid to its full ID.
# Everything acts on that ID, so no other container can be reached by name.
find_job() {
  local found
  [[ "$1" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "no job called $1"
  found=$(orb inspect --type container -f "{{.Id}} {{.Name}} {{index .Config.Labels \"$label\"}}" "hgorb-$1" 2>/dev/null) || die "no job called $1"
  [ "${found#* }" = "/hgorb-$1 1" ] || die "no job called $1"
  id=$1 cid=${found%% *}
}

containers() { # <format> <status>...
  local format=$1 state filters=()
  shift
  for state in "$@"; do filters+=(--filter "status=$state"); done
  orb ps -a --no-trunc --filter "label=$label=1" "${filters[@]}" --format "$format"
}

# Lets a job in if there is room, or with "alone" if there is no other. Each
# job locks a place while it starts, and a foreground job until it ends. After
# that its running container counts. The system drops the locks if this script
# dies.
place() { echo "$jobs/.lock$([ "$1" = 1 ] || echo ".$1")"; }
admit() { # <name> [alone]
  local running count n got=''
  [[ "$most" =~ ^[1-6]$ ]] || die "HG_ORB_JOBS must be 1 to 6"
  mkdir -p "$jobs"
  if [ "${2:-}" = alone ]; then
    for n in 1 2 3 4 5 6; do
      eval "exec $((n + 3))>>\"\$(place $n)\""
      lockf -s -t 0 $((n + 3)) || busy "$(cat "$(place "$n")") is starting or running"
    done
    got=1
  else
    for ((n = 1; n <= most; n++)); do
      exec 9>>"$(place "$n")"
      if lockf -s -t 0 9; then got=$n; break; fi
    done
    [ -n "$got" ] || busy "$(cat "$(place 1)") is starting or running"
  fi
  running=$(containers '{{.Names}}' running paused restarting) || die "OrbStack did not answer"
  count=$(grep -c . <<<"$running") || true
  [ "$count" = 0 ] || { [ "${2:-}" != alone ] && [ "$count" -lt "$most" ]; } || busy "$(names "$running") $([ "$count" = 1 ] && echo is || echo are) running"
  echo "$1" >"$(place "$got")"
}
names() { sed 's/^hgorb-//' <<<"$1" | paste -sd ' ' -; }

# The source copy only; the job's record, log and output stay.
drop_source() { rm -rf "${jobs:?}/${1:?}/project"; }

# Ends a foreground job, or one that failed to start.
finish() {
  [ -z "$cid" ] || orb rm -f "$cid" >/dev/null 2>&1 || true
  drop_source "$id"
}

prepare() { # <name> <cmd>...
  local name=$1 image_id flags cpus=${HG_ORB_CPUS:-2} memory=${HG_ORB_MEMORY:-3g} limit=${HG_ORB_LIMIT:-7200} from=${HG_ORB_FROM:-} source rom_sha1
  shift
  [[ "$name" =~ ^[a-z0-9][a-z0-9-]{0,30}$ ]] || die "job names use a-z, 0-9 and -"
  [[ "$cpus" =~ ^[1-8]$ ]] || die "HG_ORB_CPUS must be 1 to 8"
  [[ "$memory" =~ ^[1-8]g$ ]] || die "HG_ORB_MEMORY must be 1g to 8g"
  [[ "$limit" =~ ^[1-9][0-9]{0,4}$ ]] || die "HG_ORB_LIMIT must be 1 to 99999 seconds"
  if [ -n "$from" ]; then
    [[ "$from" =~ ^[a-z0-9][a-z0-9-]*$ ]] && [ -d "$jobs/$from/out" ] || die "HG_ORB_FROM: no output from $from"
  fi
  [ -f "$rom" ] || die "ROM not found; set HEARTGOLD_ROM, SOULSILVER_ROM or BLACK_ROM for this game"
  if [ "${HG_ORB_GAME:-}" = black ] && [ -n "${BLACK_ORB_ARCHIVE:-}" ]; then
    [ -f "$BLACK_ORB_ARCHIVE" ] || die "missing Black .love archive"
    BLACK_ORB_ARCHIVE=$(cd "$(dirname "$BLACK_ORB_ARCHIVE")" && pwd)/$(basename "$BLACK_ORB_ARCHIVE")
    python3 "$root/scripts/ds_lua_package.py" --verify "$BLACK_ORB_ARCHIVE" ||
      die "unsupported or stale Black archive; rebuild with python3 scripts/build_black.py"
  fi
  image_id=$(orb image inspect -f '{{.Id}}' "$image" 2>/dev/null) || die "image missing; run: orb.sh build"
  admit "$name"
  id="$name-$(date +%m%d-%H%M%S)-$$"
  if [ "${HG_ORB_GAME:-}" = black ]; then id="bw-$id"; fi
  if [ "${HG_ORB_GAME:-}" = soulsilver ]; then id="ss-$id"; fi
  trap finish EXIT
  mkdir -p "$jobs/$id/project" "$jobs/$id/out"
  source=$(python3 "$here/source_copy.py" "$root" "$jobs/$id/project")
  rom_sha1=$(shasum "$rom" | cut -d' ' -f1)
  {
    echo "run_id=$id"
    echo "started=$(date -u +%FT%TZ)"
    echo "source_sha256=$source"
    echo "image=$image_id"
    echo "rom_sha1=$rom_sha1"
    echo "limits=$cpus CPUs, $memory, $limit s"
    [ -z "$from" ] || echo "from=$from"
    echo "command=$(printf '%q ' "$@")"
  } >"$jobs/$id/job.txt"
  flags=(--name "hgorb-$id" --label "$label=1" --init --network none
    --cap-drop ALL --security-opt no-new-privileges --pids-limit 512
    --env "HG_JOB_LIMIT=$limit" --cpus "$cpus" --memory "$memory" --memory-swap "$memory" --shm-size 256m
    --read-only --tmpfs /tmp:rw,exec,mode=1777,size=1g
    --tmpfs /home/ubuntu:rw,exec,uid=1000,gid=1000,size=1g
    -v "$jobs/$id/project:/project:ro" -v "$rom:/rom/heartgold.nds:ro" -v "$jobs/$id/out:/out")
  [ -z "$from" ] || flags+=(-v "$jobs/$from/out:/in:ro")
  if [ "${HG_ORB_GAME:-}" = black ]; then
    # Use this job's copy of the display setup, including with a cached
    # guest image that predates parallel jobs.
    flags+=(--entrypoint /project/scripts/heartgold-orb/image/hg-entry
      --env BLACK_ROM=/rom/heartgold.nds --env POKEPORT_BACKGROUND=1
      --env ALSOFT_DRIVERS=null --env SDL_AUDIODRIVER=dummy)
    if [ -n "${BLACK_ORB_ARCHIVE:-}" ]; then
      flags+=(-v "$BLACK_ORB_ARCHIVE:/game/Black-Unova.love:ro")
    fi
  elif [ "${HG_ORB_GAME:-}" = soulsilver ]; then
    # The guest uses a fixed mount name, including for the reference player.
    flags+=(--env HGSS_GAME=soulsilver --env SOULSILVER_ROM=/rom/heartgold.nds
      --env POKEPORT_BACKGROUND=1)
  fi
  cid=$(orb create "${flags[@]}" "$image_id" "$@")
}

run() {
  local code=0
  prepare "$@"
  echo "run id: $id" >&2
  orb start -a "$cid" 2>&1 | tee "$jobs/$id/log.txt" || code=${PIPESTATUS[0]}
  echo "exit=$code" >>"$jobs/$id/job.txt"
  exit "$code"
}

start() {
  prepare "$@"
  orb start "$cid" >/dev/null
  trap - EXIT
  echo "$id"
}

clean_job() {
  local state
  state=$(orb inspect -f '{{.State.Status}} {{.State.ExitCode}}' "$cid")
  case "$state" in exited* | created* | dead*) ;; *) die "$id is ${state% *}; stop it first" ;; esac
  mkdir -p "$jobs/$id"
  orb logs "$cid" >"$jobs/$id/log.txt" 2>&1
  echo "exit=${state#* }" >>"$jobs/$id/job.txt"
  orb rm "$cid" >/dev/null
  drop_source "$id"
  echo "removed $id"
}

clean_all() {
  local names name copy
  # Nothing else can be starting or running now, so whatever is left is over.
  admit clean alone
  names=$(containers '{{.Names}}' exited created dead)
  for name in $names; do
    case "$name" in hgorb-*) (find_job "${name#hgorb-}"; clean_job) ;; esac
  done
  for copy in "$jobs"/*/project; do
    if [ -d "$copy" ]; then name=${copy%/project}; drop_source "${name##*/}"; fi
  done
}

status() {
  local running count
  if [ $# -gt 0 ]; then
    find_job "$1"
    orb inspect -f '{{.State.Status}} exit={{.State.ExitCode}} started={{.State.StartedAt}} finished={{.State.FinishedAt}}' "$cid"
    return
  fi
  running=$(containers '{{.Names}}' running paused restarting) || die "OrbStack did not answer"
  count=$(grep -c . <<<"$running") || true
  if [ "$count" -ge "$most" ]; then echo "busy: $(names "$running")"
  elif [ "$count" != 0 ]; then echo "$count of $most running: $(names "$running")"
  elif [ -e "$jobs/.lock" ] && ! (exec 9>>"$jobs/.lock"; lockf -s -t 0 9); then echo "busy: $(cat "$jobs/.lock") is starting"
  else echo "idle"; fi
  containers 'table {{.Names}}\t{{.Status}}\t{{.RunningFor}}' created running paused restarting exited dead | sed 's/^hgorb-//'
}

main() {
  local command=${1:-} name
  [ $# -gt 0 ] || { usage; exit 64; }
  shift
  case "$command" in
    run | start | exec) [ $# -ge 3 ] && [ "$2" = -- ] || die "usage: orb.sh $command <$([ "$command" = exec ] && echo run-id || echo name)> -- <cmd>" ;;
    logs | stop) [ $# = 1 ] || die "usage: orb.sh $command <run-id>" ;;
  esac
  case "$command" in
    build) admit build alone; orb build --builder orbstack -t "$image" "$here/image" ;;
    check) HG_ORB_LIMIT=${HG_ORB_LIMIT:-300}; run check hg-check ;;
    run | start) name=$1; shift 2; "$command" "$name" "$@" ;;
    exec) find_job "$1"; shift 2; orb exec "$cid" "$@" ;;
    status) status "$@" ;;
    logs) find_job "$1"; orb logs "$cid" 2>&1 ;;
    stop) find_job "$1"; orb stop -t 10 "$cid" >/dev/null; echo "stopped $1" ;;
    clean) if [ $# -gt 0 ]; then find_job "$1"; clean_job; else clean_all; fi ;;
    *) usage; exit 64 ;;
  esac
}

main "$@"; exit
