#!/usr/bin/env bash
# Verify the built love-nx runtime: love.nro + love.elf exist, were built from
# the current inputs (pin, patches, build script), and match the checksums
# committed in ports/switch/love-nx/love-nx.pin. The committed checksums are
# the authority: build.stamp lives in the same (cached) folder as the binaries,
# so it can only say which inputs a build came from, never vouch for its bytes.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=common.sh
. "$SCRIPT_DIR/common.sh"

LOVE_NX_DIR="$(love_nx_dir)"
STAMP="$LOVE_NX_DIR/build.stamp"

for name in love.nro love.elf; do
  [ -f "$LOVE_NX_DIR/$name" ] || fail_need_fetch "missing built $name at $LOVE_NX_DIR/$name"
done
[ -f "$STAMP" ] || fail_need_fetch "missing build stamp at $STAMP"

stamp_value() {
  local key="$1" line
  line="$(grep -E "^${key}[[:space:]]+" "$STAMP" | head -1 || true)"
  [ -n "$line" ] || fail_need_fetch "build stamp has no $key"
  printf '%s' "$line" | awk '{print $2}'
}

expected_inputs="$(love_nx_inputs_sha)"
built_inputs="$(stamp_value inputs)"
[ "$built_inputs" = "$expected_inputs" ] \
  || fail_need_fetch "love-nx was built from other inputs (expected $expected_inputs, got $built_inputs)"

check_pinned() {
  local name="$1" key="$2" expected actual
  expected="$(love_nx_pin "$key")"
  actual="$(sha256_file "$LOVE_NX_DIR/$name")"
  [ "$actual" = "$expected" ] \
    || fail "$name checksum mismatch (expected $expected from $key in love-nx.pin, got $actual)"
}
check_pinned love.nro LOVE_NRO_SHA256
check_pinned love.elf LOVE_ELF_SHA256
