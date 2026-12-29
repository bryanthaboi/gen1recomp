#!/bin/bash
# Guest-only LÖVE capture runner for HeartGold OrbStack comparison.
# Runs inside the OrbStack container (via scripts/heartgold-orb/orb.sh).
# Never launches LÖVE on macOS.
set -euo pipefail

if [ "$(uname -s)" != "Linux" ] || [ ! -r /rom/heartgold.nds ] || [ ! -d /out ]; then
  echo "love_guest.sh: run inside the OrbStack guest via scripts/heartgold-orb/love.sh or orb.sh" >&2
  exit 64
fi

OUT_DIR="${ORB_LOVE_OUT:-/out/love}"
mkdir -p "$OUT_DIR/raw"

# If melonDS already wrote milestones.json in the same job, adopt its matched
# clock/trainer/name/walk parameters for any ORB_* variable not already set.
# Emit plain `export VAR='...'` via shlex.quote (never inside double quotes) so
# values with spaces or shell metacharacters are passed verbatim without exec.
MELON_META="${ORB_MELONDS_META:-/out/melonds/milestones.json}"
if [ -f "$MELON_META" ]; then
  meta_exports="$(python3 - "$MELON_META" <<'PY'
import json, os, shlex, sys

try:
    d = json.loads(open(sys.argv[1], encoding="utf-8").read())
except Exception as exc:
    sys.stderr.write(f"love_guest.sh: failed to parse {sys.argv[1]}: {exc}\n")
    sys.exit(1)

if not isinstance(d, dict):
    sys.exit(0)

def emit(env_key, value):
    if not os.environ.get(env_key):
        print(f"export {env_key}={shlex.quote(str(value))}")

clk = d.get("clock")
if isinstance(clk, str) and ":" in clk:
    parts = clk.strip().split("T")[-1].split(":")
    if len(parts) >= 2 and parts[0].isdigit() and parts[1].isdigit():
        emit("ORB_CLOCK_HOUR", str(int(parts[0])))
        emit("ORB_CLOCK_MINUTE", str(int(parts[1])))

for key, env_key in (("trainer", "ORB_TRAINER"), ("name", "ORB_NAME")):
    v = d.get(key)
    if isinstance(v, str) and v.strip():
        emit(env_key, v.strip())

walk = d.get("walk_seq")
if isinstance(walk, list):
    walk = " ".join(str(x).strip() for x in walk if str(x).strip())
if isinstance(walk, str) and walk.strip():
    emit("ORB_WALK_SEQ", " ".join(walk.strip().split()))
PY
)"
  eval "$meta_exports"
fi

export ORB_LOVE_OUT="$OUT_DIR"
RAW_HOUR="${ORB_CLOCK_HOUR:-12}"
RAW_MIN="${ORB_CLOCK_MINUTE:-0}"
[[ "$RAW_HOUR" =~ ^[0-9]{1,2}$ ]] && [[ "$RAW_MIN" =~ ^[0-9]{1,2}$ ]] || {
  echo "love_guest.sh: invalid clock ORB_CLOCK_HOUR='$RAW_HOUR' ORB_CLOCK_MINUTE='$RAW_MIN'" >&2
  exit 64
}
export ORB_CLOCK_HOUR="$((10#$RAW_HOUR))"
export ORB_CLOCK_MINUTE="$((10#$RAW_MIN))"
if [ "$ORB_CLOCK_HOUR" -lt 0 ] || [ "$ORB_CLOCK_HOUR" -gt 23 ] || [ "$ORB_CLOCK_MINUTE" -lt 0 ] || [ "$ORB_CLOCK_MINUTE" -gt 59 ]; then
  echo "love_guest.sh: clock out of range ($ORB_CLOCK_HOUR:$ORB_CLOCK_MINUTE)" >&2
  exit 64
fi
export ORB_TRAINER="${ORB_TRAINER:-ethan}"
if [ -z "${ORB_NAME:-}" ]; then
  case "$(printf '%s' "$ORB_TRAINER" | tr '[:upper:]' '[:lower:]')" in
    lyra|female|girl) ORB_NAME="LYRA" ;;
    *) ORB_NAME="ETHAN" ;;
  esac
fi
export ORB_NAME
export ORB_WALK_SEQ="${ORB_WALK_SEQ:-left left down}"
export ORB_EXTRA_SCENE="${ORB_EXTRA_SCENE:-}"

echo "== orb_love: trainer=$ORB_TRAINER name=$ORB_NAME walk='$ORB_WALK_SEQ' clock=$(printf '%02d:%02d' "$ORB_CLOCK_HOUR" "$ORB_CLOCK_MINUTE")"
hg-driver tests/drivers/heartgold_orb_compare.lua

for required in milestones.json title.png bedroom_start.png bedroom_walk.png \
                raw/title.png raw/bedroom_start.png raw/bedroom_walk.png; do
  if [ ! -s "$OUT_DIR/$required" ]; then
    echo "love_guest.sh: missing expected capture $OUT_DIR/$required" >&2
    exit 1
  fi
done

echo "== orb_love: captures verified in $OUT_DIR"
ls -la "$OUT_DIR" "$OUT_DIR/raw"
