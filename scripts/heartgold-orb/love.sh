#!/bin/bash
# Run the native LÖVE HeartGold comparison capture inside OrbStack via orb.sh.
# Usage:
#   scripts/heartgold-orb/love.sh [--bg] [--trainer ethan|lyra] [--name NAME]
#                                 [--walk "left left down"] [--clock 12:00]
#                                 [--extra menu]
# Never launches LÖVE on macOS. Outputs land under .build/heartgold-orb/<run-id>/out/love/.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
MODE="run"
TRAINER="${ORB_TRAINER:-ethan}"
NAME="${ORB_NAME:-}"
WALK="${ORB_WALK_SEQ:-left left down}"
CLOCK="${ORB_CLOCK:-12:00}"
EXTRA="${ORB_EXTRA_SCENE:-}"
JOB_NAME="love-capture"

while [ $# -gt 0 ]; do
  case "$1" in
    --bg|--background) MODE="start"; shift ;;
    --fg|--foreground) MODE="run"; shift ;;
    --name-job) JOB_NAME="$2"; shift 2 ;;
    --trainer) TRAINER="$2"; shift 2 ;;
    --name) NAME="$2"; shift 2 ;;
    --walk) WALK="$2"; shift 2 ;;
    --clock) CLOCK="$2"; shift 2 ;;
    --extra) EXTRA="$2"; shift 2 ;;
    -h|--help)
      sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *) echo "love.sh: unknown argument: $1" >&2; exit 64 ;;
  esac
done

if [[ "$CLOCK" =~ ^([0-9]{1,2}):([0-9]{2})$ ]]; then
  HOUR=$((10#${BASH_REMATCH[1]}))
  MIN=$((10#${BASH_REMATCH[2]}))
elif [[ "$CLOCK" =~ ^([0-9]{1,2})$ ]]; then
  HOUR=$((10#${BASH_REMATCH[1]}))
  MIN=0
else
  echo "love.sh: invalid --clock '$CLOCK' (expected HH:MM)" >&2
  exit 64
fi
if [ "$HOUR" -lt 0 ] || [ "$HOUR" -gt 23 ] || [ "$MIN" -lt 0 ] || [ "$MIN" -gt 59 ]; then
  echo "love.sh: --clock '$CLOCK' out of range (00:00..23:59)" >&2
  exit 64
fi

if [ -z "$NAME" ]; then
  case "$(printf '%s' "$TRAINER" | tr '[:upper:]' '[:lower:]')" in
    lyra|female|girl) NAME="LYRA" ;;
    *) NAME="ETHAN" ;;
  esac
fi

exec "$HERE/orb.sh" "$MODE" "$JOB_NAME" -- \
  env "ORB_TRAINER=$TRAINER" \
      "ORB_NAME=$NAME" \
      "ORB_WALK_SEQ=$WALK" \
      "ORB_CLOCK_HOUR=$HOUR" \
      "ORB_CLOCK_MINUTE=$MIN" \
      "ORB_EXTRA_SCENE=$EXTRA" \
  bash /project/scripts/heartgold-orb/love_guest.sh
