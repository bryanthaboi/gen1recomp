#!/usr/bin/env bash
# Build the pinned love-nx runtime (love.nro + love.elf) from source.
#
# Usage: scripts/switch/fetch_love_nx.sh
#
# Reads ports/switch/love-nx/love-nx.pin, then:
#   1. checks out LOVE_NX_COMMIT of love-nx (verified by commit id),
#   2. downloads the pinned CA bundle from curl.se (verified by SHA-256),
#   3. applies ports/switch/love-nx/*.patch -- the native HTTPS bridge
#      (love.system.httpRequest / httpDownload / httpPost) that stock love-nx
#      lacks, so save sync and downloads have a transport on Switch,
#   4. builds with love-nx's own build.sh, in the pinned devkitPro Docker image
#      (scripts/switch/dkp-docker.image, the image love-nx's CI uses) or with a
#      native devkitPro install on Linux,
#   5. writes .bazinga/love-nx/$RUNTIME_TAG/{love.nro,love.elf,build.stamp}.
#
# Idempotent: when build.stamp matches the current inputs (pin, patches, this
# script) and the binaries' checksums, exits 0 without rebuilding.
#
# Env:
#   GEN1_LOVE_NX_BUILD=docker|native  force a build route (default: auto)
#   GEN1_DKP_IMAGE                    override the Docker image
#   GEN1_LOVE_NX_REPO_URL             override the love-nx git URL (selftests)
#   GEN1_CACERT_BASE_URL              override the CA bundle base URL (selftests)
#
# Does NOT install devkitPro, dkp-pacman packages or Docker.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=common.sh
. "$SCRIPT_DIR/common.sh"

PATCH_DIR="$ROOT/ports/switch/love-nx"
DKP_IMAGE_FILE="$ROOT/scripts/switch/dkp-docker.image"

RUNTIME_TAG="$(love_nx_pin RUNTIME_TAG)"
LOVE_NX_REPO="${GEN1_LOVE_NX_REPO_URL:-$(love_nx_pin LOVE_NX_REPO)}"
LOVE_NX_TAG="$(love_nx_pin LOVE_NX_TAG)"
LOVE_NX_COMMIT="$(love_nx_pin LOVE_NX_COMMIT)"
CACERT_NAME="$(love_nx_pin CACERT_NAME)"
CACERT_SHA256="$(love_nx_pin CACERT_SHA256)"
CACERT_URL="${GEN1_CACERT_BASE_URL:-https://curl.se/ca}/$CACERT_NAME"

LOVE_NX_DIR="$(love_nx_dir)"
SRC_DIR="$ROOT/.bazinga/src/love-nx-$LOVE_NX_TAG"
CACHE_DIR="$ROOT/.bazinga/cache"
CACERT="$CACHE_DIR/$CACERT_NAME"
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

# Downloads url → dest. On failure prints structured error (URL, tool status, retry).
download_file() {
  local url="$1"
  local dest="$2"
  local rc=0 http_code errf

  if command -v curl >/dev/null 2>&1; then
    errf="$(mktemp "${TMPDIR:-/tmp}/love-nx-curl.XXXXXX")"
    http_code="$(curl -fL --retry 3 --retry-delay 1 -o "$dest" -w '%{http_code}' \
      "$url" 2>"$errf")" || rc=$?
    if [ "$rc" -ne 0 ]; then
      fail_download "$url" \
        "curl exit $rc; HTTP status ${http_code:-unknown}; $(tr '\n' ' ' <"$errf" | sed 's/[[:space:]]*$//')" \
        "$dest"
    fi
    rm -f "$errf"
  elif command -v wget >/dev/null 2>&1; then
    errf="$(mktemp "${TMPDIR:-/tmp}/love-nx-wget.XXXXXX")"
    wget -O "$dest" "$url" 2>"$errf" || rc=$?
    if [ "$rc" -ne 0 ]; then
      fail_download "$url" \
        "wget exit $rc; $(tr '\n' ' ' <"$errf" | sed 's/[[:space:]]*$//')" \
        "$dest"
    fi
    rm -f "$errf"
  else
    fail "need curl or wget to download the CA bundle
  retry: scripts/build_switch.sh --fetch
  See docs/switch-build.md (mode --fetch)."
  fi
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
rm -rf "$SRC_DIR"
mkdir -p "$SRC_DIR"
GIT_ERR="$(mktemp "${TMPDIR:-/tmp}/love-nx-git.XXXXXX")"
GIT_RC=0
{
  git -C "$SRC_DIR" init -q &&
  git -C "$SRC_DIR" fetch -q --depth 1 "$LOVE_NX_REPO" "$LOVE_NX_COMMIT" &&
  git -C "$SRC_DIR" -c advice.detachedHead=false checkout -q FETCH_HEAD
} 2>"$GIT_ERR" || GIT_RC=$?
if [ "$GIT_RC" -ne 0 ]; then
  DETAIL="git exit $GIT_RC; $(tr '\n' ' ' <"$GIT_ERR" | sed 's/[[:space:]]*$//')"
  rm -f "$GIT_ERR"
  fail_download "$LOVE_NX_REPO" "$DETAIL" "$SRC_DIR"
fi
rm -f "$GIT_ERR"
GOT_COMMIT="$(git -C "$SRC_DIR" rev-parse HEAD)"
[ "$GOT_COMMIT" = "$LOVE_NX_COMMIT" ] \
  || fail "love-nx commit mismatch (expected $LOVE_NX_COMMIT, got $GOT_COMMIT)"

# ---------------------------------------------------------------------------
# 2. Pinned CA bundle
# ---------------------------------------------------------------------------
mkdir -p "$CACHE_DIR"
if [ ! -f "$CACERT" ] || [ "$(sha256_file "$CACERT")" != "$CACERT_SHA256" ]; then
  say "downloading $CACERT_NAME"
  TMP_CA="$(mktemp "${TMPDIR:-/tmp}/love-nx-cacert.XXXXXX")"
  download_file "$CACERT_URL" "$TMP_CA"
  GOT_CA="$(sha256_file "$TMP_CA")"
  if [ "$GOT_CA" != "$CACERT_SHA256" ]; then
    rm -f "$TMP_CA"
    fail "$CACERT_NAME checksum mismatch (expected $CACERT_SHA256, got $GOT_CA) — $CACERT_URL
  retry: scripts/build_switch.sh --fetch"
  fi
  mv "$TMP_CA" "$CACERT"
fi

# ---------------------------------------------------------------------------
# 3. Patches + compiled-in CA bundle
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

# A raw string keeps the PEM byte-for-byte; refuse a bundle that would end it.
if grep -q ')CERTS"' "$CACERT"; then
  fail "$CACERT_NAME contains the raw-string delimiter )CERTS\""
fi
CA_INC="$SRC_DIR/repo/love/src/modules/system/nx/ca_bundle.inc"
{
  printf '// Generated by scripts/switch/fetch_love_nx.sh from %s.\n' "$CACERT_NAME"
  printf 'static const char kCaBundle[] = R"CERTS('
  cat "$CACERT"
  printf ')CERTS";\n'
} > "$CA_INC"

# ---------------------------------------------------------------------------
# 4. Build
# ---------------------------------------------------------------------------
resolve_dkp_image() {
  if [ -n "${GEN1_DKP_IMAGE:-}" ]; then
    printf '%s' "$GEN1_DKP_IMAGE"
    return 0
  fi
  [ -f "$DKP_IMAGE_FILE" ] || fail "missing Docker image pin: $DKP_IMAGE_FILE"
  local line
  line="$(grep -v '^[[:space:]]*#' "$DKP_IMAGE_FILE" | grep -v '^[[:space:]]*$' | head -1 || true)"
  [ -n "$line" ] || fail "empty Docker image pin: $DKP_IMAGE_FILE"
  printf '%s' "$line"
}

cpu_count() {
  getconf _NPROCESSORS_ONLN 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4
}

ROUTE="${GEN1_LOVE_NX_BUILD:-auto}"
if [ "$ROUTE" = "auto" ]; then
  # love-nx's build.sh assumes GNU userland (nproc, cp -u), so a native build
  # is only attempted on Linux with every portlib present; elsewhere the
  # Docker image is the same environment love-nx's own CI builds in.
  if [ "$(uname -s)" = "Linux" ] && love_nx_native_ready; then
    ROUTE=native
  elif command -v docker >/dev/null 2>&1; then
    ROUTE=docker
  else
    fail_love_nx_toolchain
  fi
fi

JOBS="${JOBS:-$(cpu_count)}"
case "$ROUTE" in
  native)
    love_nx_native_ready || fail_love_nx_toolchain
    say "building love-nx natively (JOBS=$JOBS)"
    (cd "$SRC_DIR" && JOBS="$JOBS" ./build.sh)
    ;;
  docker)
    command -v docker >/dev/null 2>&1 || fail_love_nx_toolchain
    IMAGE="$(resolve_dkp_image)"
    say "building love-nx in Docker ($IMAGE, JOBS=$JOBS)"
    docker run --rm \
      -v "$SRC_DIR":/src -w /src \
      -e JOBS="$JOBS" \
      "$IMAGE" \
      bash -c 'git config --global --add safe.directory "*" && ./build.sh'
    ;;
  *)
    fail "GEN1_LOVE_NX_BUILD must be docker or native (got $ROUTE)"
    ;;
esac

for f in love.nro love.elf; do
  [ -s "$SRC_DIR/dist/$f" ] || fail "love-nx build produced no $f"
done

# ---------------------------------------------------------------------------
# 5. Install + stamp
# ---------------------------------------------------------------------------
rm -rf "$LOVE_NX_DIR"
mkdir -p "$LOVE_NX_DIR"
cp "$SRC_DIR/dist/love.nro" "$SRC_DIR/dist/love.elf" "$LOVE_NX_DIR/"
cat > "$LOVE_NX_DIR/build.stamp" <<EOF
inputs $INPUTS_SHA
commit $LOVE_NX_COMMIT
cacert $CACERT_NAME
love.nro $(sha256_file "$LOVE_NX_DIR/love.nro")
love.elf $(sha256_file "$LOVE_NX_DIR/love.elf")
EOF

"$ROOT/scripts/switch/verify_love_nx.sh"
say "love-nx $RUNTIME_TAG ready at $LOVE_NX_DIR"
