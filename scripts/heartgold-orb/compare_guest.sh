#!/bin/bash
# Guest-side end-to-end comparison workflow (melonDS + LÖVE + side-by-side compare).
# Runs inside ONE OrbStack container via scripts/heartgold-orb/compare.sh -> orb.sh.
# Preserves all raw uncropped captures under /out/melonds and /out/love and writes
# labeled native-aspect dual-screen comparisons under /out/compare.
set -euo pipefail

if [ "$(uname -s)" != "Linux" ] || [ ! -r /rom/heartgold.nds ] || [ ! -d /out ]; then
  echo "compare_guest.sh: run inside the OrbStack guest via scripts/heartgold-orb/compare.sh or orb.sh" >&2
  exit 64
fi

if [ -n "${ORB_EXTRA_SCENE:-}" ]; then
  echo "compare_guest.sh: ORB_EXTRA_SCENE is only supported by love.sh (melonDS does not capture extra scenes)" >&2
  exit 64
fi

MELON_DIR="${ORB_MELONDS_OUT:-/out/melonds}"
LOVE_DIR="${ORB_LOVE_OUT:-/out/love}"
COMP_DIR="${ORB_COMPARE_OUT:-/out/compare}"
mkdir -p "$MELON_DIR" "$LOVE_DIR/raw" "$COMP_DIR"

# 1) Reference melonDS capture (skip only if pre-populated via ORB_SKIP_MELONDS=1).
if [ "${ORB_SKIP_MELONDS:-0}" != "1" ]; then
  echo "== [1/3] Running headless melonDS reference capture -> $MELON_DIR"
  export MELONDS_OUT="$MELON_DIR"
  if [ -n "${ORB_MELONDS_CMD:-}" ]; then
    bash -c "$ORB_MELONDS_CMD"
  else
    python3 /project/scripts/heartgold-orb/melonds.py run
  fi
fi

# 2) Native LÖVE capture (fresh throwaway import + dual-screen matched scenes).
if [ "${ORB_SKIP_LOVE:-0}" != "1" ]; then
  echo "== [2/3] Running native LÖVE capture -> $LOVE_DIR"
  ORB_LOVE_OUT="$LOVE_DIR" ORB_MELONDS_META="$MELON_DIR/milestones.json" \
    bash /project/scripts/heartgold-orb/love_guest.sh
fi

# 3) Side-by-side comparison & objective diagnostics (never fails on renderer pixel delta).
echo "== [3/3] Generating labeled side-by-side comparisons -> $COMP_DIR"
python3 /project/scripts/heartgold-orb/compare_images.py \
  --melonds-dir "$MELON_DIR" \
  --love-dir "$LOVE_DIR" \
  --out-dir "$COMP_DIR"

echo "== compare_guest.sh complete"
echo "   melonDS raw: $MELON_DIR"
echo "   LÖVE raw:    $LOVE_DIR"
echo "   compare:     $COMP_DIR"
