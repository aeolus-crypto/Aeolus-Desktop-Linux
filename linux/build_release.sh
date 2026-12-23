#!/usr/bin/env bash
# Full Linux release build from a clean checkout or source archive: engine + tor (build_portable.sh, in Docker), then the
# AppImage and .deb with electron-builder from the lockfile (npm ci). SOURCE_DATE_EPOCH is the commit time,
# so rebuilding the same commit gives the same files (check with linux/check_reproducible.sh).
# Output: app/dist/. Then sign on the release machine: linux/sign_release.sh app/dist --version ...
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-$(git -C "$ROOT" log -1 --format=%ct 2>/dev/null || stat -c %Y "$ROOT/README.md")}"
export TZ=UTC LC_ALL=C
[ -z "$(git -C "$ROOT" status --porcelain --untracked-files=no 2>/dev/null)" ] || echo "warning: uncommitted changes; this build is not reproducible from the commit" >&2
"$ROOT/linux/build_portable.sh"
cd "$ROOT/app"
npm ci --no-audit --no-fund
npm test
rm -rf dist
npm run dist:linux
cd dist && sha256sum *.AppImage *.deb
