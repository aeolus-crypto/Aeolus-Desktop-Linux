#!/usr/bin/env bash
# Builds the current commit twice in two fresh clones and compares the results byte for byte.
#   linux/check_reproducible.sh [workdir]
# Prints the differing files (diffoscope, if installed, explains why). Exit 0 only if everything matches.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
W="${1:-$(mktemp -d)}"
REV="$(git -C "$ROOT" rev-parse HEAD)"
for n in a b; do
  rm -rf "$W/$n"; git clone -q "$ROOT" "$W/$n"; git -C "$W/$n" checkout -q "$REV"
  # share the downloaded, hash-checked sources; everything else is built from scratch
  mkdir -p "$W/$n/linux/work"; [ -d "$ROOT/linux/work/sources" ] && cp -a "$ROOT/linux/work/sources" "$W/$n/linux/work/"
  [ -d "$ROOT/zephyr-engine/work" ] && cp -a "$ROOT/zephyr-engine/work" "$W/$n/zephyr-engine/" && rm -rf "$W/$n/zephyr-engine/work/build"
  "$W/$n/linux/build_release.sh" > "$W/$n.log" 2>&1 || { echo "build $n failed, see $W/$n.log" >&2; exit 1; }
done
sums() { (cd "$1" && find app/resources/bin app/dist -maxdepth 2 -type f \( -name '*.AppImage' -o -name '*.deb' -o -path '*resources/bin/*' \) | LC_ALL=C sort | xargs sha256sum); }
if diff <(sums "$W/a") <(sums "$W/b"); then echo "REPRODUCIBLE: $REV"; sums "$W/a"; exit 0; fi
echo "NOT reproducible: see differences above" >&2
command -v diffoscope >/dev/null && for f in $(diff <(sums "$W/a") <(sums "$W/b") | awk '/^</{print $3}'); do diffoscope "$W/a/$f" "$W/b/$f" | head -50; done
exit 1
