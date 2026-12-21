#!/usr/bin/env bash
# Signs a release on the release manager's own machine (where the private keys live; never in CI or a
# shared folder). Run after `npm run dist:linux`.
#
#   linux/sign_release.sh <dist-dir> --version 1.0.1 --seq 2 --url https://github.com/.../releases/tag/v1.0.1 \
#       [--security] [--notes "text"] [--expires-days 90]
#
# Environment:
#   GPG_KEY      fingerprint of the release GPG key (must match linux/keys/aeolus-release.fpr)
#   UPDATE_KEY   path to the Ed25519 private key PEM that signs update.json (openssl asks for its passphrase)
#
# Writes into <dist-dir>: SHA256SUMS, SHA256SUMS.asc (armored detached GPG signature), update.json and
# update.json.sig (raw Ed25519 signature), then re-verifies everything with linux/verify_release.sh using
# only the public keys in linux/keys/. --seq must grow with every published manifest: the app refuses a
# manifest whose seq is lower than one it has already seen.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
DIST="${1:?dist dir}"; shift
VERSION= SEQ= URL= SECURITY=false NOTES= DAYS=90
while [ $# -gt 0 ]; do
  case "$1" in
    --version) VERSION="$2"; shift 2;; --seq) SEQ="$2"; shift 2;; --url) URL="$2"; shift 2;;
    --security) SECURITY=true; shift;; --notes) NOTES="$2"; shift 2;; --expires-days) DAYS="$2"; shift 2;;
    *) echo "unknown option $1" >&2; exit 2;;
  esac
done
[ -n "$VERSION" ] && [ -n "$SEQ" ] && [ -n "$URL" ] || { echo "--version, --seq and --url are required" >&2; exit 2; }
: "${GPG_KEY:?set GPG_KEY to the release key fingerprint}" "${UPDATE_KEY:?set UPDATE_KEY to the update signing key PEM}"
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

# update.json: deterministic JSON (fixed key order, no trailing newline); files are the AppImages
VERSION="$VERSION" SEQ="$SEQ" URL="$URL" SECURITY="$SECURITY" NOTES="$NOTES" DAYS="$DAYS" node -e '
  const fs = require("fs"); const e = process.env;
  const sums = fs.readFileSync("SHA256SUMS", "utf8").trim().split("\n").map((l) => l.split(/\s+\*?/));
  const now = new Date(); now.setUTCMilliseconds(0);
  const m = { schema: 1, app: "aeolus-wallet-desktop", channel: "stable", version: e.VERSION, seq: Number(e.SEQ),
    released: now.toISOString().replace(".000Z", "Z"),
    expires: new Date(now.getTime() + Number(e.DAYS) * 864e5).toISOString().replace(".000Z", "Z"),
    url: e.URL, files: sums.filter(([, n]) => n.endsWith(".AppImage")).map(([h, n]) => ({ name: n, sha256: h })),
    security: e.SECURITY === "true" };
  if (e.NOTES) m.notes = e.NOTES;
  fs.writeFileSync("update.json", JSON.stringify(m, null, 1));'
openssl pkeyutl -sign -rawin -inkey "$UPDATE_KEY" -in update.json -out update.json.sig
[ "$(stat -c %s update.json.sig)" = 64 ] || { echo "update.json.sig is not a 64-byte Ed25519 signature" >&2; exit 1; }

"$HERE/verify_release.sh" . "$KEYS"
echo "signed: SHA256SUMS SHA256SUMS.asc update.json update.json.sig"
