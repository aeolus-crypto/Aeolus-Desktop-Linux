#!/usr/bin/env bash
# Development build. FFI_DIR is the unpacked zephyr-wallet-ffi release named in linux/deps.env; without it the
# release is fetched and checked against its pinned sha256.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/linux/deps.env"
OUT="${OUT:-$ROOT/engine/build}"
if [ -z "${FFI_DIR:-}" ]; then
  SRC="$ROOT/linux/work/sources"; FFI_DIR="$ROOT/linux/work/ffi-$FFI_VERSION"
  mkdir -p "$SRC" "$FFI_DIR"
  echo "$FFI_SHA256  $SRC/$FFI_FILE" | sha256sum -c --quiet - 2>/dev/null ||
    curl --proto '=https' --tlsv1.2 -fL --retry 3 -o "$SRC/$FFI_FILE" "$FFI_URLS"
  echo "$FFI_SHA256  $SRC/$FFI_FILE" | sha256sum -c -
  tar -xzf "$SRC/$FFI_FILE" -C "$FFI_DIR" --strip-components=1 --no-same-owner
fi
cmake -S "$ROOT/engine" -B "$OUT" -DCMAKE_BUILD_TYPE=Release -DZEPHYR_FFI_LIB="$FFI_DIR/lib/libzephyr_wallet_ffi.a"
cmake --build "$OUT" -j"$(nproc)"
strip "$OUT/aeolus-engine"
"$ROOT/engine/check_hardening.sh" "$OUT/aeolus-engine"
mkdir -p "$ROOT/app/resources/bin"
cp "$OUT/aeolus-engine" "$ROOT/app/resources/bin/"
