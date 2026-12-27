#!/usr/bin/env bash
# GPG_KEY=<fingerprint> linux/sign_release.sh <dist-dir>
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
DIST="${1:?dist dir}"
: "${GPG_KEY:?set GPG_KEY to the release key fingerprint}"
KEYS="${KEYS_DIR:-$HERE/keys}"
EXPECT="$(tr -d ' \n' < "$KEYS/aeolus-release.fpr" 2>/dev/null || true)"
[ -n "$EXPECT" ] || { echo "$KEYS/aeolus-release.fpr is missing: add the release key first" >&2; exit 1; }
[ "$(echo "$GPG_KEY" | tr -d ' ' | tr a-f A-F)" = "$(echo "$EXPECT" | tr a-f A-F)" ] || { echo "GPG_KEY is not the published release key $EXPECT" >&2; exit 1; }

cd "$DIST"
shopt -s nullglob
FILES=(*.AppImage *.deb *.tar.gz)
[ ${#FILES[@]} -gt 0 ] || { echo "nothing to sign in $DIST" >&2; exit 1; }
sha256sum "${FILES[@]}" | LC_ALL=C sort -k2 > SHA256SUMS
rm -f SHA256SUMS.asc
gpg --batch --yes --armor --detach-sign --local-user "$GPG_KEY!" --digest-algo SHA512 -o SHA256SUMS.asc SHA256SUMS

"$HERE/verify_release.sh" . "$KEYS"
echo "signed: SHA256SUMS SHA256SUMS.asc"
