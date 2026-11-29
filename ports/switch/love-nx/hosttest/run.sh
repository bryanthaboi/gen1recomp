#!/usr/bin/env bash
# Run the love-nx HTTPS bridge host test (see test_http.cpp).
#
# Usage: ports/switch/love-nx/hosttest/run.sh
#
# Needs Docker and the network, and a patched love-nx source tree from
# scripts/build_switch.sh --fetch (it reads Http.cpp from
# .bazinga/src/love-nx-<tag>/). Builds curl 7.69.1 (the version in devkitPro's
# Switch portlibs) on mbedtls 2.28.10 in debian:bookworm, trusting Debian's CA
# store, then links the bridge against them and runs the checks. The Switch
# build does TLS in the console's ssl service instead, which this cannot
# exercise.

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../../.." && pwd)"
# shellcheck source=../../../../scripts/switch/common.sh
. "$ROOT/scripts/switch/common.sh"

NX_DIR="$ROOT/.bazinga/src/love-nx-$(love_nx_pin LOVE_NX_TAG)/repo/love/src/modules/system/nx"
for f in Http.cpp Http.h; do
  [ -f "$NX_DIR/$f" ] || fail_need_fetch "missing patched love-nx source $NX_DIR/$f"
done
command -v docker >/dev/null 2>&1 || fail "the host test needs Docker"

say "building and running the bridge host test in debian:bookworm"
docker run --rm \
  -v "$NX_DIR":/nx:ro \
  -v "$HERE":/test:ro \
  debian:bookworm bash -c '
set -euo pipefail
apt-get update -qq >/dev/null
apt-get install -y -qq build-essential cmake curl zlib1g-dev ca-certificates >/dev/null 2>&1
cd /tmp
curl -sSfL -o mbedtls.tgz https://github.com/Mbed-TLS/mbedtls/archive/refs/tags/v2.28.10.tar.gz
echo "0f2e0525903a89ae1d39ce439d858be66933bda54c5b6102b72a29ed8fe7c088  mbedtls.tgz" | sha256sum -c --quiet
tar xzf mbedtls.tgz
cmake -S mbedtls-2.28.10 -B mb -DENABLE_TESTING=OFF -DENABLE_PROGRAMS=OFF \
  -DCMAKE_INSTALL_PREFIX=/opt/dep >/dev/null
cmake --build mb -j"$(nproc)" >/dev/null && cmake --install mb >/dev/null
curl -sSfL -o curl.tgz https://curl.se/download/curl-7.69.1.tar.gz
echo "01ae0c123dee45b01bbaef94c0bc00ed2aec89cb2ee0fd598e0d302a6b5e0a98  curl.tgz" | sha256sum -c --quiet
tar xzf curl.tgz
cd curl-7.69.1
./configure -q --prefix=/opt/dep --with-mbedtls=/opt/dep --without-ssl \
  --disable-shared --disable-ldap --without-libidn2 --without-nghttp2 \
  --without-brotli --without-zstd --without-librtmp --without-libpsl \
  --with-ca-bundle=/etc/ssl/certs/ca-certificates.crt --without-ca-path >/dev/null 2>&1
make -j"$(nproc)" >/dev/null 2>&1 && make install >/dev/null 2>&1
mkdir -p /tmp/stub/common && : > /tmp/stub/common/config.h
g++ -std=c++17 -O1 -DLOVE_NX -I/tmp/stub -I/nx -I/opt/dep/include \
  /nx/Http.cpp /test/test_http.cpp -o /tmp/test_http \
  /opt/dep/lib/libcurl.a /opt/dep/lib/libmbedtls.a /opt/dep/lib/libmbedx509.a \
  /opt/dep/lib/libmbedcrypto.a -lz -lpthread
/tmp/test_http
'
