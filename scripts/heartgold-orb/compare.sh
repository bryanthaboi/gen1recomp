#!/bin/bash
# One reproducible background command comparing melonDS (US HeartGold ROM) and
# Gen1Recomp native LÖVE/Lua in OrbStack via scripts/heartgold-orb/orb.sh.
#
# Usage:
#   scripts/heartgold-orb/compare.sh [--bg | --fg] [--trainer ethan|lyra]
#                                    [--name NAME] [--walk "left left down"]
#                                    [--clock 12:00] [--melonds-cmd CMD]
#
# Defaults to background mode (orb.sh start), printing the run id immediately.
# Monitor with:
#   scripts/heartgold-orb/orb.sh status <run-id>
#   scripts/heartgold-orb/orb.sh logs <run-id>
#   scripts/heartgold-orb/orb.sh stop <run-id>
# Outputs live privately under .build/heartgold-orb/<run-id>/out/{melonds,love,compare}/.
# Never opens any macOS GUI window or writes beside your ROM or live saves.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
MODE="start"
JOB_NAME="hg-compare"
TRAINER="${ORB_TRAINER:-}"
NAME="${ORB_NAME:-}"
WALK="${ORB_WALK_SEQ:-}"
CLOCK="${ORB_CLOCK:-}"
MELONDS_CMD="${ORB_MELONDS_CMD:-}"

while [ $# -gt 0 ]; do
  case "$1" in
    --bg|--background) MODE="start"; shift ;;
    --fg|--foreground) MODE="run"; shift ;;
    --name-job) JOB_NAME="$2"; shift 2 ;;
    --trainer) TRAINER="$2"; shift 2 ;;
    --name) NAME="$2"; shift 2 ;;
    --walk) WALK="$2"; shift 2 ;;
    --clock) CLOCK="$2"; shift 2 ;;
    --melonds-cmd) MELONDS_CMD="$2"; shift 2 ;;
    --extra|--extra=*)
      echo "compare.sh: --extra is only supported by love.sh (melonDS does not capture extra scenes); run scripts/heartgold-orb/love.sh --extra ... instead" >&2
      exit 64
      ;;
    -h|--help)
      sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *) echo "compare.sh: unknown argument: $1" >&2; exit 64 ;;
  esac
done

if [ -n "${ORB_EXTRA_SCENE:-}" ]; then
  echo "compare.sh: ORB_EXTRA_SCENE is only supported by love.sh (melonDS does not capture extra scenes); unset ORB_EXTRA_SCENE or use scripts/heartgold-orb/love.sh" >&2
  exit 64
fi

env_args=()
[ -n "$TRAINER" ] && env_args+=("ORB_TRAINER=$TRAINER")
[ -n "$NAME" ] && env_args+=("ORB_NAME=$NAME")
[ -n "$WALK" ] && env_args+=("ORB_WALK_SEQ=$WALK")
[ -n "$MELONDS_CMD" ] && env_args+=("ORB_MELONDS_CMD=$MELONDS_CMD")
if [ -n "$CLOCK" ]; then
  if [[ "$CLOCK" =~ ^([0-9]{1,2}):([0-9]{2})$ ]]; then
    HOUR=$((10#${BASH_REMATCH[1]}))
    MIN=$((10#${BASH_REMATCH[2]}))
  elif [[ "$CLOCK" =~ ^([0-9]{1,2})$ ]]; then
    HOUR=$((10#${BASH_REMATCH[1]}))
    MIN=0
  else
    echo "compare.sh: invalid --clock '$CLOCK' (expected HH:MM)" >&2
    exit 64
  fi
  if [ "$HOUR" -lt 0 ] || [ "$HOUR" -gt 23 ] || [ "$MIN" -lt 0 ] || [ "$MIN" -gt 59 ]; then
    echo "compare.sh: --clock '$CLOCK' out of range (00:00..23:59)" >&2
    exit 64
  fi
  env_args+=("ORB_CLOCK_HOUR=$HOUR" "ORB_CLOCK_MINUTE=$MIN")
fi

if [ ${#env_args[@]} -gt 0 ]; then
  exec "$HERE/orb.sh" "$MODE" "$JOB_NAME" -- \
    env "${env_args[@]}" bash /project/scripts/heartgold-orb/compare_guest.sh
else
  exec "$HERE/orb.sh" "$MODE" "$JOB_NAME" -- \
    bash /project/scripts/heartgold-orb/compare_guest.sh
fi
