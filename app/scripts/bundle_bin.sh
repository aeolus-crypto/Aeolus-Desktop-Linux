#!/usr/bin/env bash
# Puts aeolus-engine and tor, with the shared libraries they need beyond the base system, into
# resources/bin (+ resources/bin/lib, rpath $ORIGIN/lib), so the AppImage runs on any recent
# x86_64 distribution without extra packages. glibc, libstdc++, libgcc, libudev and libsystemd
# stay the system's.
set -euo pipefail
cd "$(dirname "$0")/.."
BIN=resources/bin; LIB=$BIN/lib
mkdir -p "$LIB"
[ -x "$BIN/aeolus-engine" ] || { echo "build the engine first: ../engine/build.sh" >&2; exit 1; }
TOR="${TOR_BIN:-$(command -v tor || true)}"
[ -n "$TOR" ] && install -m 0755 "$TOR" "$BIN/tor"
SKIP='^(linux-vdso|ld-linux|libc\.so|libm\.so|libdl|libpthread|librt|libstdc\+\+|libgcc_s|libudev|libsystemd)'
for B in "$BIN/aeolus-engine" ${TOR:+"$BIN/tor"}; do
  ldd "$B" | awk '$3 ~ /^\// {print $1, $3}' | while read -r NAME PATHNAME; do
    if ! echo "$NAME" | grep -Eq "$SKIP"; then cp -L "$PATHNAME" "$LIB/$NAME"; fi
  done
  patchelf --set-rpath '$ORIGIN/lib' "$B"
done
for L in "$LIB"/*.so*; do patchelf --set-rpath '$ORIGIN' "$L" 2>/dev/null || true; done
ls -la "$BIN" "$LIB" | head -40
"$BIN/aeolus-engine" < /dev/null | head -1
