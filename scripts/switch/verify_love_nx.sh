#!/usr/bin/env bash
# Verify the built love-nx runtime: love.nro + love.elf exist, were built from
# the current inputs (pin, patches, build script), and still match the
# checksums recorded when they were built.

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

for name in love.nro love.elf; do
  expected="$(stamp_value "$name")"
  actual="$(sha256_file "$LOVE_NX_DIR/$name")"
  [ "$actual" = "$expected" ] \
    || fail "$name checksum mismatch (expected $expected, got $actual)"
done
