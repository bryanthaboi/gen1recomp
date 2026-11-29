#!/usr/bin/env bash
# Write build-info.json for Switch artifacts.
#
# Usage: scripts/switch/write_build_info.sh OUTPUT.json [VERSION]

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# shellcheck source=common.sh
. "$ROOT/scripts/switch/common.sh"
OUTPUT="${1:-}"
VERSION="${2:-}"

[ -n "$OUTPUT" ] || fail "usage: $0 OUTPUT.json [VERSION]"

LOVE_NX_TAG="$(love_nx_pin RUNTIME_TAG)"
LOVE_NX_COMMIT="$(love_nx_pin LOVE_NX_COMMIT)"
LOVE_NX_INPUTS="$(love_nx_inputs_sha)"

if [ -z "$VERSION" ]; then
  VERSION="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo dev)"
fi

GIT_COMMIT="$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo unknown)"
GIT_SHORT="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo dev)"
BUILT_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

# Checksums of the runtime actually built (recorded in its build.stamp);
# "unbuilt" when packaging runs before --fetch, e.g. in offline selftests.
stamp_sha() {
  local stamp line
  stamp="$(love_nx_dir)/build.stamp"
  line="$(grep -E "^$1[[:space:]]+" "$stamp" 2>/dev/null | head -1 || true)"
  if [ -n "$line" ]; then printf '%s' "$line" | awk '{print $2}'; else printf 'unbuilt'; fi
}

LOVE_NRO_SHA="$(stamp_sha love.nro)"
LOVE_ELF_SHA="$(stamp_sha love.elf)"

mkdir -p "$(dirname "$OUTPUT")"
cat > "$OUTPUT" <<EOF
{
  "version": "$VERSION",
  "gitCommit": "$GIT_SHORT",
  "gitCommitFull": "$GIT_COMMIT",
  "loveNxTag": "$LOVE_NX_TAG",
  "loveNxCommit": "$LOVE_NX_COMMIT",
  "loveNxInputs": "$LOVE_NX_INPUTS",
  "loveNxChecksums": {
    "love.nro": "$LOVE_NRO_SHA",
    "love.elf": "$LOVE_ELF_SHA"
  },
  "builtAt": "$BUILT_AT"
}
EOF
