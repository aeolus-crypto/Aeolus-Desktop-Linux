#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/linux/deps.env"
WORK="$ROOT/linux/work"
SRC="$WORK/sources"

if [ "${1:-}" != "--inside" ]; then
  mkdir -p "$SRC"
  fetch() {
    local FILE="$1" SHA="$2" URLS="$3" U
    if [ -f "$SRC/$FILE" ] && echo "$SHA  $SRC/$FILE" | sha256sum -c --quiet - 2>/dev/null; then return 0; fi
    rm -f "$SRC/$FILE"
    for U in $URLS; do
      echo "fetch $U"
      curl --proto '=https' --tlsv1.2 -fL --retry 3 --connect-timeout 30 -o "$SRC/$FILE.part" "$U" || continue
      if echo "$SHA  $SRC/$FILE.part" | sha256sum -c --quiet - 2>/dev/null; then mv "$SRC/$FILE.part" "$SRC/$FILE"; return 0; fi
      echo "sha256 MISMATCH for $U" >&2; rm -f "$SRC/$FILE.part"
    done
    echo "could not fetch $FILE with sha256 $SHA" >&2; exit 1
  }
  fetch "$OPENSSL_FILE" "$OPENSSL_SHA256" "$OPENSSL_URLS"
  fetch "$FFI_FILE" "$FFI_SHA256" "$FFI_URLS"
  fetch "$LIBEVENT_FILE" "$LIBEVENT_SHA256" "$LIBEVENT_URLS"
  fetch "$TOR_FILE" "$TOR_SHA256" "$TOR_URLS"
  fetch "$ZLIB_FILE" "$ZLIB_SHA256" "$ZLIB_URLS"
  SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-$(git -C "$ROOT" log -1 --format=%ct 2>/dev/null || stat -c %Y "$ROOT/README.md")}"
  CA="${BUILD_CA_BUNDLE:-}"
  for F in /etc/ssl/certs/ca-certificates.crt /etc/pki/tls/certs/ca-bundle.crt /etc/ssl/ca-bundle.pem; do
    [ -n "$CA" ] || [ ! -f "$F" ] || CA="$F"
  done
  [ -f "$CA" ] || { echo "no CA certificates found: install ca-certificates or set BUILD_CA_BUNDLE" >&2; exit 1; }
  exec docker run --rm --network host -e http_proxy -e https_proxy -e HTTP_PROXY -e HTTPS_PROXY -e no_proxy \
    -e SOURCE_DATE_EPOCH="$SOURCE_DATE_EPOCH" -v "$(readlink -f "$CA"):/etc/aeolus-build-ca.crt:ro" ${EXTRA_DOCKER_ARGS:-} \
    -v "$ROOT:/src" -w /src "$BUILD_IMAGE" bash /src/linux/build_portable.sh --inside
fi

export DEBIAN_FRONTEND=noninteractive LC_ALL=C TZ=UTC
SRC=/src/linux/work/sources
BUILD_CA=/etc/aeolus-build-ca.crt
echo "Acquire::https::CAInfo \"$BUILD_CA\";" > /etc/apt/apt.conf.d/99ca
export CURL_CA_BUNDLE="$BUILD_CA" GIT_SSL_CAINFO="$BUILD_CA"
S="https://snapshot.ubuntu.com/ubuntu/$APT_SNAPSHOT"
printf 'deb %s jammy main universe\ndeb %s jammy-updates main universe\ndeb %s jammy-security main universe\n' "$S" "$S" "$S" > /etc/apt/sources.list
rm -f /etc/apt/sources.list.d/*
apt-get update -qq --error-on=any
apt-get install -y -qq --no-install-recommends build-essential cmake pkg-config git ca-certificates python3 \
  patchelf file libseccomp-dev >/dev/null
NP=$(nproc)
P=/src/linux/work/prefix
BLD=/tmp/deps
MAP="-ffile-prefix-map=/src=. -ffile-prefix-map=$BLD=deps -ffile-prefix-map=/tmp=tmp"
HARD="-O2 -fPIC -fstack-protector-strong -D_FORTIFY_SOURCE=2"
export PKG_CONFIG_PATH="$P/lib/pkgconfig"
STAMP="$P/.complete-$(cat /src/linux/deps.env /src/linux/build_portable.sh | sha256sum | cut -c1-16)"

unpack() {
  local D="$BLD/$(basename "$1" | sed -E 's/\.(orig\.)?tar\.(gz|bz2|xz)$//')"
  rm -rf "$D" && mkdir -p "$D" && tar -xf "$SRC/$1" -C "$D" --strip-components 1 --no-same-owner && echo "$D"
}
if [ ! -f "$STAMP" ]; then
  rm -rf "$P" "$BLD"; mkdir -p "$P" "$BLD"
  export CFLAGS="$HARD $MAP" CXXFLAGS="$HARD $MAP"
  D=$(unpack "$OPENSSL_FILE"); (cd "$D" && ./Configure linux-x86_64 no-shared no-dso no-engine no-tests no-docs \
      no-ssl3 no-weak-ssl-ciphers --prefix="$P" --libdir=lib --openssldir=/etc/ssl $CFLAGS >/dev/null &&
    make -j$NP build_libs >/dev/null && make install_dev >/dev/null)
  D=$(unpack "$ZLIB_FILE"); (cd "$D" && ./configure --static --prefix="$P" >/dev/null && make -j$NP libz.a >/dev/null &&
    mkdir -p "$P/include" "$P/lib" && cp zlib.h zconf.h "$P/include/" && cp libz.a "$P/lib/")
  D=$(unpack "$LIBEVENT_FILE"); (cd "$D" && ./configure -q --prefix="$P" --disable-shared --enable-static --with-pic \
      --disable-openssl --disable-libevent-regress --disable-samples --disable-debug-mode && make -j$NP >/dev/null && make install >/dev/null)
  unset CFLAGS CXXFLAGS
  rm -f "$P"/lib/*.la; rm -rf "$BLD"; touch "$STAMP"
fi
echo "== static dependencies of tor: OpenSSL $OPENSSL_VERSION, libevent $LIBEVENT_VERSION, zlib $ZLIB_VERSION"

rm -rf /tmp/ffi && mkdir /tmp/ffi && tar -xzf "$SRC/$FFI_FILE" -C /tmp/ffi --strip-components=1 --no-same-owner
cmp /tmp/ffi/include/zephyr_wallet_ffi.h /src/engine/third_party/zephyr_wallet_ffi.h
EB=/src/linux/work/engine-build
rm -rf $EB
cmake -S /src/engine -B $EB -DCMAKE_BUILD_TYPE=Release -DZEPHYR_FFI_LIB=/tmp/ffi/lib/libzephyr_wallet_ffi.a -DCMAKE_CXX_FLAGS="$MAP" >/dev/null
cmake --build $EB -j$NP >/dev/null

rm -rf /tmp/tor && mkdir /tmp/tor && tar -xzf "$SRC/$TOR_FILE" -C /tmp/tor --strip-components=1 --no-same-owner
(cd /tmp/tor && CFLAGS="-O2 $MAP" ./configure -q --disable-asciidoc --disable-manpage --disable-html-manual \
   --disable-unittests --disable-systemd --disable-lzma --disable-zstd --disable-module-relay --disable-module-dirauth \
   --enable-static-openssl --with-openssl-dir="$P" --enable-static-libevent --with-libevent-dir="$P" \
   --enable-static-zlib --with-zlib-dir="$P" >/dev/null &&
 make -j$NP >/dev/null)

BIN=/src/app/resources/bin; rm -rf $BIN; mkdir -p $BIN/lib
install -m 0755 $EB/aeolus-engine $BIN/aeolus-engine; strip --strip-all $BIN/aeolus-engine
install -m 0755 /tmp/tor/src/app/tor $BIN/tor; strip --strip-all $BIN/tor
SKIP='^(linux-vdso|ld-linux|libc\.so|libm\.so|libdl|libpthread|librt|libgcc_s|libudev|libsystemd)'
for B in $BIN/aeolus-engine $BIN/tor; do
  ldd $B | awk '$3 ~ /^\// {print $1, $3}' | while read -r N L; do echo "$N" | grep -Eq "$SKIP" || cp -L "$L" $BIN/lib/$N; done
  patchelf --set-rpath '$ORIGIN/lib' $B
done
/src/engine/check_hardening.sh $BIN/aeolus-engine
for L in $BIN/lib/*.so*; do patchelf --set-rpath '$ORIGIN' $L; done
if ls $BIN/lib | grep -Eq '^lib(ssl|crypto|event|z\.so|zephyr)'; then
  echo "ERROR: a system copy of a pinned library was bundled:" >&2; ls $BIN/lib >&2; exit 1
fi
{
  echo "built-from: $(git -C /src rev-parse HEAD 2>/dev/null || echo unknown)"
  echo "image: $BUILD_IMAGE"; echo "apt-snapshot: $APT_SNAPSHOT"; echo "source-date-epoch: $SOURCE_DATE_EPOCH"
  echo "zephyr-wallet-ffi $FFI_VERSION, openssl $OPENSSL_VERSION, libevent $LIBEVENT_VERSION, zlib $ZLIB_VERSION, tor $TOR_VERSION"
  (cd $BIN && find . -type f ! -name BUILDINFO | LC_ALL=C sort | xargs sha256sum)
} > $BIN/BUILDINFO
touch -h -d "@$SOURCE_DATE_EPOCH" $BIN/* $BIN/lib/* $BIN/lib $BIN
chown -R "$(stat -c %u:%g /src)" $BIN $EB $P 2>/dev/null || true
echo "== bundled helper libraries:"; ls $BIN/lib
echo "== glibc needed:"; for f in $BIN/aeolus-engine $BIN/tor $BIN/lib/*; do objdump -T $f | grep -o 'GLIBC_[0-9.]*' ; done | sort -Vu | tail -1
$BIN/aeolus-engine </dev/null | head -1; $BIN/tor --version | head -1
echo "== libraries in tor:"; $BIN/tor --library-versions
