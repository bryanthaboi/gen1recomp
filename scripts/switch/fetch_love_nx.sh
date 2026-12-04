#!/usr/bin/env bash
# Build the pinned love-nx runtime (love.nro + love.elf) from source.
#
# Usage: scripts/switch/fetch_love_nx.sh
#
# Reads ports/switch/love-nx/love-nx.pin, then:
#   1. checks out LOVE_NX_COMMIT of love-nx (verified by commit id),
#   2. applies ports/switch/love-nx/*.patch -- the native HTTPS bridge
#      (love.system.httpRequest) that stock love-nx lacks, so save sync has a
#      transport on Switch,
#   3. builds with love-nx's own build.sh inside DKP_IMAGE from the pin (the
#      devkitPro image love-nx's own CI builds in, pinned by digest), or with
#      a native devkitPro install on Linux when asked (GEN1_LOVE_NX_BUILD),
#   4. writes .bazinga/love-nx/$RUNTIME_TAG/{love.nro,love.elf,build.stamp}.
#
# The build must reproduce LOVE_NRO_SHA256 / LOVE_ELF_SHA256 from the pin
# exactly; a build that differs is refused and nothing is installed.
#
# Idempotent: when build.stamp matches the current inputs (pin, patches, this
# script) and the binaries match the pinned checksums, exits 0 without
# rebuilding.
#
# Env:
#   GEN1_LOVE_NX_BUILD=docker|native  build route (default docker; native is
#                                     Linux-only and uses whatever devkitPro is
#                                     installed, so it is for local work, not
#                                     release builds)
#   GEN1_LOVE_NX_REPO_URL             override the love-nx git URL (selftests)
#
# Does NOT install devkitPro, dkp-pacman packages or Docker.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=common.sh
. "$SCRIPT_DIR/common.sh"

PATCH_DIR="$ROOT/ports/switch/love-nx"

RUNTIME_TAG="$(love_nx_pin RUNTIME_TAG)"
LOVE_NX_REPO="${GEN1_LOVE_NX_REPO_URL:-$(love_nx_pin LOVE_NX_REPO)}"
LOVE_NX_TAG="$(love_nx_pin LOVE_NX_TAG)"
LOVE_NX_COMMIT="$(love_nx_pin LOVE_NX_COMMIT)"
DKP_IMAGE="$(love_nx_pin DKP_IMAGE)"
DKP_PLATFORM="$(love_nx_pin DKP_PLATFORM)"

LOVE_NX_DIR="$(love_nx_dir)"
SRC_DIR="$ROOT/.bazinga/src/love-nx-$LOVE_NX_TAG"
INPUTS_SHA="$(love_nx_inputs_sha)"

fail_download() {
  local url="$1"
  local detail="$2"
  rm -rf "${3:-}"
  fail "download failed: $url
  detail: $detail
  retry: scripts/build_switch.sh --fetch
  See docs/switch-build.md (mode --fetch)."
}

# ---------------------------------------------------------------------------
# Already built from these exact inputs?
# ---------------------------------------------------------------------------
if "$ROOT/scripts/switch/verify_love_nx.sh" >/dev/null 2>&1; then
  say "love-nx $RUNTIME_TAG already built and verified ($INPUTS_SHA) — skipping build"
  exit 0
fi

command -v git >/dev/null 2>&1 || fail "need git to fetch love-nx source"

# ---------------------------------------------------------------------------
# 1. Source at the pinned commit
# ---------------------------------------------------------------------------
say "fetching love-nx $LOVE_NX_TAG ($LOVE_NX_COMMIT)"
# Fetched beside the old tree and swapped in only once it is verified, so a
# failed fetch (offline, selftests) leaves a working source tree alone.
FETCH_DIR="$SRC_DIR.fetching"
rm -rf "$FETCH_DIR"
mkdir -p "$FETCH_DIR"
GIT_ERR="$(mktemp "${TMPDIR:-/tmp}/love-nx-git.XXXXXX")"
GIT_RC=0
{
  git -C "$FETCH_DIR" init -q &&
  git -C "$FETCH_DIR" fetch -q --depth 1 "$LOVE_NX_REPO" "$LOVE_NX_COMMIT" &&
  git -C "$FETCH_DIR" -c advice.detachedHead=false checkout -q FETCH_HEAD
} 2>"$GIT_ERR" || GIT_RC=$?
if [ "$GIT_RC" -ne 0 ]; then
  DETAIL="git exit $GIT_RC; $(tr '\n' ' ' <"$GIT_ERR" | sed 's/[[:space:]]*$//')"
  rm -f "$GIT_ERR"
  fail_download "$LOVE_NX_REPO" "$DETAIL" "$FETCH_DIR"
fi
rm -f "$GIT_ERR"
GOT_COMMIT="$(git -C "$FETCH_DIR" rev-parse HEAD)"
if [ "$GOT_COMMIT" != "$LOVE_NX_COMMIT" ]; then
  rm -rf "$FETCH_DIR"
  fail "love-nx commit mismatch (expected $LOVE_NX_COMMIT, got $GOT_COMMIT)"
fi
rm -rf "$SRC_DIR"
mv "$FETCH_DIR" "$SRC_DIR"

# ---------------------------------------------------------------------------
# 2. Patches
# ---------------------------------------------------------------------------
PATCHES=()
while IFS= read -r p; do PATCHES+=("$p"); done \
  < <(find "$PATCH_DIR" -maxdepth 1 -name '*.patch' | LC_ALL=C sort)
[ "${#PATCHES[@]}" -gt 0 ] || fail "no love-nx patches in $PATCH_DIR"
for p in "${PATCHES[@]}"; do
  say "applying $(basename "$p")"
  git -C "$SRC_DIR" apply --whitespace=nowarn "$p" \
    || fail "patch does not apply to love-nx $LOVE_NX_COMMIT: $p"
done

# ---------------------------------------------------------------------------
# 3. Build
# ---------------------------------------------------------------------------
cpu_count() {
  getconf _NPROCESSORS_ONLN 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4
}

ROUTE="${GEN1_LOVE_NX_BUILD:-docker}"
JOBS="${JOBS:-$(cpu_count)}"
case "$ROUTE" in
  native)
    [ "$(uname -s)" = "Linux" ] || fail "GEN1_LOVE_NX_BUILD=native needs Linux (love-nx's build.sh assumes GNU nproc / cp -u)"
    love_nx_native_ready || fail_love_nx_toolchain
    say "building love-nx natively (JOBS=$JOBS)"
    (cd "$SRC_DIR" && JOBS="$JOBS" ./build.sh)
    ;;
  docker)
    command -v docker >/dev/null 2>&1 || fail_love_nx_toolchain
    say "building love-nx in Docker ($DKP_IMAGE, $DKP_PLATFORM, JOBS=$JOBS)"
    # Run as the calling user so the build tree stays deletable without root
    # (rootful Docker on Linux would otherwise leave root-owned files behind).
    docker run --rm --platform "$DKP_PLATFORM" \
      --user "$(id -u):$(id -g)" -e HOME=/tmp \
      -v "$SRC_DIR":/src -w /src \
      -e JOBS="$JOBS" \
      "$DKP_IMAGE" \
      bash -c 'git config --global --add safe.directory "*" && ./build.sh'
    ;;
  *)
    fail "GEN1_LOVE_NX_BUILD must be docker or native (got $ROUTE)"
    ;;
esac

for f in love.nro love.elf; do
  [ -s "$SRC_DIR/dist/$f" ] || fail "love-nx build produced no $f"
done

# The committed checksums decide what ships. A build that differs is not
# installed, so the cache never holds an engine nobody pinned.
GOT_NRO="$(sha256_file "$SRC_DIR/dist/love.nro")"
GOT_ELF="$(sha256_file "$SRC_DIR/dist/love.elf")"
WANT_NRO="$(love_nx_pin LOVE_NRO_SHA256)"
WANT_ELF="$(love_nx_pin LOVE_ELF_SHA256)"
if [ "$GOT_NRO" != "$WANT_NRO" ] || [ "$GOT_ELF" != "$WANT_ELF" ]; then
  fail "love-nx build does not match the checksums pinned in love-nx.pin
  love.nro  pinned $WANT_NRO
            built  $GOT_NRO
  love.elf  pinned $WANT_ELF
            built  $GOT_ELF
  If you changed the pin or a patch on purpose, put the built values in
  ports/switch/love-nx/love-nx.pin (LOVE_NRO_SHA256 / LOVE_ELF_SHA256).
  Otherwise the toolchain differs from the pinned image$( [ "$ROUTE" = native ] && printf ' (native builds are not pinned; use the default Docker route)')."
fi

# ---------------------------------------------------------------------------
# 4. Install + stamp
# ---------------------------------------------------------------------------
rm -rf "$LOVE_NX_DIR"
mkdir -p "$LOVE_NX_DIR"
cp "$SRC_DIR/dist/love.nro" "$SRC_DIR/dist/love.elf" "$LOVE_NX_DIR/"
cat > "$LOVE_NX_DIR/build.stamp" <<EOF
inputs $INPUTS_SHA
route $ROUTE
image $([ "$ROUTE" = docker ] && printf '%s %s' "$DKP_IMAGE" "$DKP_PLATFORM" || printf 'native devkitPro')
commit $LOVE_NX_COMMIT
love.nro $(sha256_file "$LOVE_NX_DIR/love.nro")
love.elf $(sha256_file "$LOVE_NX_DIR/love.elf")
EOF

"$ROOT/scripts/switch/verify_love_nx.sh"
say "love-nx $RUNTIME_TAG ready at $LOVE_NX_DIR"
