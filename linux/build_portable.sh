#!/usr/bin/env bash
# Builds aeolus-engine and tor in a pinned Ubuntu 22.04 container (glibc 2.35), so the Linux packages run
# on Ubuntu 22.04+, Linux Mint 21+, Debian 12+, Fedora 36+ and other distributions of that age or newer.
#
# Reproducible: pinned image digest, apt from the Ubuntu snapshot in deps.env, SOURCE_DATE_EPOCH from
# the commit, build paths mapped out of the binaries. linux/check_reproducible.sh builds twice and compares.
#
# Run on the host:  linux/build_portable.sh   (needs docker and git)
#   BUILD_CA_BUNDLE=/path/ca.crt   CA certificates to use instead of this computer's own (mounted, used by apt/curl/git)
# Output: app/resources/bin/{aeolus-engine,tor,lib/}, plus app/resources/bin/BUILDINFO
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/linux/deps.env"
WORK="$ROOT/linux/work"            # git-ignored
SRC="$WORK/sources"

if [ "${1:-}" != "--inside" ]; then
  case "$UNBOUND_SHA256" in @*) echo "linux/deps.env: unbound pin not filled in" >&2; exit 1;; esac
  mkdir -p "$SRC"
  fetch() {  # <file> <sha256> <urls>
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
  fetch "$SODIUM_FILE" "$SODIUM_SHA256" "$SODIUM_URLS"
  fetch "$EXPAT_FILE" "$EXPAT_SHA256" "$EXPAT_URLS"
  fetch "$UNBOUND_FILE" "$UNBOUND_SHA256" "$UNBOUND_URLS"
  fetch "$ZEROMQ_FILE" "$ZEROMQ_SHA256" "$ZEROMQ_URLS"
  fetch "$BOOST_FILE" "$BOOST_SHA256" "$BOOST_URLS"
  fetch "$LIBEVENT_FILE" "$LIBEVENT_SHA256" "$LIBEVENT_URLS"
  fetch "$TOR_FILE" "$TOR_SHA256" "$TOR_URLS"
  fetch "$ZLIB_FILE" "$ZLIB_SHA256" "$ZLIB_URLS"
  # pinned zephyr + zephyr-cpp (by commit) with the security backports
  Z="$ROOT/zephyr-engine"
  KEY="$(cd "$Z" && find patches scripts pins.env -type f -print0 | sort -z | xargs -0 cat | sha256sum)"
  if [ "$(cat "$Z/work/ready" 2>/dev/null)" != "$KEY" ]; then
    rm -f "$Z/work/ready"
    ZIOS_BACKPORTS=1 "$Z/scripts/setup_tree.sh"
    echo "$KEY" > "$Z/work/ready"
  fi
  # A downloaded source archive has no .git; its files carry the commit time.
  SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-$(git -C "$ROOT" log -1 --format=%ct 2>/dev/null || stat -c %Y "$ROOT/README.md")}"
  # The snapshot server only answers over https, and the bare image has no CA certificates of its own.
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
# apt from the dated snapshot: the same package versions on every build. apt checks the archive signature.
BUILD_CA=/etc/aeolus-build-ca.crt
echo "Acquire::https::CAInfo \"$BUILD_CA\";" > /etc/apt/apt.conf.d/99ca
export CURL_CA_BUNDLE="$BUILD_CA" GIT_SSL_CAINFO="$BUILD_CA"
S="https://snapshot.ubuntu.com/ubuntu/$APT_SNAPSHOT"
printf 'deb %s jammy main universe\ndeb %s jammy-updates main universe\ndeb %s jammy-security main universe\n' "$S" "$S" "$S" > /etc/apt/sources.list
rm -f /etc/apt/sources.list.d/*
apt-get update -qq --error-on=any
# No libssl/libsodium/libunbound/libzmq/libboost/libexpat/libevent -dev packages: those come from deps.env.
apt-get install -y -qq --no-install-recommends build-essential cmake pkg-config git ca-certificates python3 \
  patchelf bzip2 xz-utils file libhidapi-dev libusb-1.0-0-dev libunwind-dev liblzma-dev \
  libseccomp-dev >/dev/null
NP=$(nproc)
P=/src/linux/work/prefix                        # static dependency prefix (cached between builds)
BLD=/tmp/deps
MAP="-ffile-prefix-map=/src=. -ffile-prefix-map=$BLD=deps -ffile-prefix-map=/tmp=tmp"
HARD="-O2 -fPIC -fstack-protector-strong -D_FORTIFY_SOURCE=2"
export PKG_CONFIG_PATH="$P/lib/pkgconfig"
STAMP="$P/.complete-$(cat /src/linux/deps.env /src/linux/build_portable.sh | sha256sum | cut -c1-16)"

unpack() {  # <file> -> prints the directory
  local D="$BLD/$(basename "$1" | sed -E 's/\.(orig\.)?tar\.(gz|bz2|xz)$//')"
  rm -rf "$D" && mkdir -p "$D" && tar -xf "$SRC/$1" -C "$D" --strip-components 1 --no-same-owner && echo "$D"
}
if [ ! -f "$STAMP" ]; then
  rm -rf "$P" "$BLD"; mkdir -p "$P" "$BLD"
  export CFLAGS="$HARD $MAP" CXXFLAGS="$HARD $MAP"
  D=$(unpack "$OPENSSL_FILE"); (cd "$D" && ./Configure linux-x86_64 no-shared no-dso no-engine no-tests no-docs \
      no-ssl3 no-weak-ssl-ciphers --prefix="$P" --libdir=lib --openssldir=/etc/ssl $CFLAGS >/dev/null &&
    make -j$NP build_libs >/dev/null && make install_dev >/dev/null)
  D=$(unpack "$SODIUM_FILE"); (cd "$D" && ./configure -q --prefix="$P" --disable-shared --enable-static --with-pic && make -j$NP >/dev/null && make install >/dev/null)
  D=$(unpack "$EXPAT_FILE"); cmake -S "$D/expat" -B "$D/b" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$P" \
    -DCMAKE_INSTALL_LIBDIR=lib -DEXPAT_SHARED_LIBS=OFF -DEXPAT_BUILD_TOOLS=OFF -DEXPAT_BUILD_EXAMPLES=OFF \
    -DEXPAT_BUILD_TESTS=OFF -DEXPAT_BUILD_DOCS=OFF -DEXPAT_BUILD_FUZZERS=OFF -DCMAKE_POSITION_INDEPENDENT_CODE=ON >/dev/null
  cmake --build "$D/b" -j$NP >/dev/null && cmake --install "$D/b" >/dev/null
  D=$(unpack "$UNBOUND_FILE"); (cd "$D" && ./configure -q --prefix="$P" --disable-shared --enable-static --with-pic \
      --with-libunbound-only --with-ssl="$P" --with-libexpat="$P" --with-libevent=no --without-pyunbound \
      --without-pythonmodule --disable-flto --with-pthreads --sysconfdir=/etc && make -j$NP >/dev/null && make install >/dev/null)
  # zeromq (Zephyr's CMake requires it; the wallet does not use it)
  D=$(unpack "$ZEROMQ_FILE"); (cd "$D" && ./configure -q --prefix="$P" --disable-shared --enable-static --with-pic \
      --without-libsodium --disable-curve --without-docs --disable-Werror && make -j$NP src/libzmq.la >/dev/null &&
    make install-libLTLIBRARIES install-includeHEADERS install-pkgconfigDATA >/dev/null)
  D=$(unpack "$BOOST_FILE"); (cd "$D" && ./bootstrap.sh --without-icu \
      --with-libraries=chrono,date_time,filesystem,locale,program_options,regex,serialization,system,thread >/dev/null &&
    ./b2 -j$NP -d0 variant=release link=static runtime-link=shared threading=multi cxxstd=17 --layout=system \
      boost.locale.icu=off cxxflags="$CXXFLAGS" cflags="$CFLAGS" --prefix="$P" install)
  D=$(unpack "$ZLIB_FILE"); (cd "$D" && ./configure --static --prefix="$P" >/dev/null && make -j$NP libz.a >/dev/null &&
    mkdir -p "$P/include" "$P/lib" && cp zlib.h zconf.h "$P/include/" && cp libz.a "$P/lib/")
  D=$(unpack "$LIBEVENT_FILE"); (cd "$D" && ./configure -q --prefix="$P" --disable-shared --enable-static --with-pic \
      --disable-openssl --disable-libevent-regress --disable-samples --disable-debug-mode && make -j$NP >/dev/null && make install >/dev/null)
  unset CFLAGS CXXFLAGS
  rm -f "$P"/lib/*.la; rm -rf "$BLD"; touch "$STAMP"
fi
echo "== static dependencies: OpenSSL $OPENSSL_VERSION, libsodium $SODIUM_VERSION, unbound $UNBOUND_VERSION, expat $EXPAT_VERSION, zeromq $ZEROMQ_VERSION, Boost $BOOST_VERSION, libevent $LIBEVENT_VERSION"

export CMAKE_POLICY_VERSION_MINIMUM=3.5
DEPS_ARGS=(-DCMAKE_PREFIX_PATH="$P" -DOPENSSL_ROOT_DIR="$P" -DOPENSSL_USE_STATIC_LIBS=ON -DBOOST_ROOT="$P"
  -DBoost_NO_SYSTEM_PATHS=ON -DBoost_USE_STATIC_LIBS=ON -DBoost_NO_BOOST_CMAKE=ON)
ZB=/src/zephyr-engine/work/build/zephyr-jammy
cmake -S /src/zephyr-engine/work/zephyr -B $ZB -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTS=OFF -DUSE_CCACHE=OFF \
  -DUSE_DEVICE_TREZOR=OFF -DBUILD_DOCUMENTATION=OFF -DUSE_READLINE=OFF -DSTATIC=OFF "${DEPS_ARGS[@]}" \
  -DARCH=x86-64 -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DCMAKE_C_FLAGS="-DFORCE_USE_HEAP=1 $MAP" -DCMAKE_CXX_FLAGS="$MAP" >/dev/null
make -C $ZB -j$NP wallet cryptonote_protocol >/dev/null
EB=/src/linux/work/engine-build
. /src/zephyr-engine/pins.env
SOURCES="zephyr $ZEPHYR_TAG ${ZEPHYR_SHA:0:12}, zephyr-cpp ${ZEPHYR_CPP_SHA:0:12}, backports on, desktop Linux-x86_64"
cmake -S /src/engine -B $EB -DCMAKE_BUILD_TYPE=Release -DZEPHYR_CPP=/src/zephyr-engine/work/zephyr-cpp \
  -DZEPHYR_SRC=/src/zephyr-engine/work/zephyr -DZEPHYR_BUILD=$ZB -DZIOS_SOURCES="$SOURCES" \
  -DAEOLUS_STATIC_DEPS=ON "${DEPS_ARGS[@]}" -DCMAKE_C_FLAGS="$MAP" -DCMAKE_CXX_FLAGS="$MAP" >/dev/null
cmake --build $EB -j$NP >/dev/null

# tor: statically linked against the pinned OpenSSL and libevent; seccomp sandbox compiled in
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
for L in $BIN/lib/*.so*; do patchelf --set-rpath '$ORIGIN' $L; done
# none of the pinned libraries may come from the system
if ls $BIN/lib | grep -Eq '^lib(ssl|crypto|sodium|unbound|zmq|boost|icu|expat|event|z\.so)'; then
  echo "ERROR: a system copy of a pinned library was bundled:" >&2; ls $BIN/lib >&2; exit 1
fi
{
  echo "built-from: $(git -C /src rev-parse HEAD 2>/dev/null || echo unknown)"
  echo "image: $BUILD_IMAGE"; echo "apt-snapshot: $APT_SNAPSHOT"; echo "source-date-epoch: $SOURCE_DATE_EPOCH"
  echo "openssl $OPENSSL_VERSION, libsodium $SODIUM_VERSION, unbound $UNBOUND_VERSION, expat $EXPAT_VERSION, zeromq $ZEROMQ_VERSION, boost $BOOST_VERSION, libevent $LIBEVENT_VERSION, zlib $ZLIB_VERSION, tor $TOR_VERSION"
  (cd $BIN && find . -type f ! -name BUILDINFO | LC_ALL=C sort | xargs sha256sum)
} > $BIN/BUILDINFO
touch -h -d "@$SOURCE_DATE_EPOCH" $BIN/* $BIN/lib/* $BIN/lib $BIN
chown -R "$(stat -c %u:%g /src)" $BIN $EB $ZB $P 2>/dev/null || true
echo "== bundled helper libraries:"; ls $BIN/lib
echo "== glibc needed:"; for f in $BIN/aeolus-engine $BIN/tor $BIN/lib/*; do objdump -T $f | grep -o 'GLIBC_[0-9.]*' ; done | sort -Vu | tail -1
$BIN/aeolus-engine </dev/null | head -1; $BIN/tor --version | head -1
echo "== libraries in tor:"; $BIN/tor --library-versions
