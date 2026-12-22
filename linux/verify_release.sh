#!/usr/bin/env bash
# Verifies a downloaded Aeolus release with only the published public keys.
#
#   linux/verify_release.sh <dir-with-downloads> [keys-dir]
#
# keys-dir (default linux/keys) holds aeolus-release.asc (GPG public key), aeolus-release.fpr (its
# fingerprint). Checks that SHA256SUMS.asc is a good signature by exactly that fingerprint and that every
# file listed in SHA256SUMS that is present matches. Exits non-zero on any failure.
#
# For users without this repo, the same check by hand:
#   gpg --import aeolus-release.asc
#   gpg --verify SHA256SUMS.asc SHA256SUMS      # "Good signature", fingerprint as published
#   sha256sum -c --ignore-missing SHA256SUMS    # "Aeolus-Wallet-...AppImage: OK"
set -euo pipefail
DIR="${1:?dir}"; KEYS="${2:-$(cd "$(dirname "$0")" && pwd)/keys}"
KEYS="$(cd "$KEYS" && pwd)"
cd "$DIR"
EXPECT="$(tr -d ' \n' < "$KEYS/aeolus-release.fpr" | tr a-f A-F)"
[ ${#EXPECT} = 40 ] || { echo "FAIL: no release key fingerprint in $KEYS/aeolus-release.fpr" >&2; exit 1; }
[ -f SHA256SUMS ] && [ -f SHA256SUMS.asc ] || { echo "FAIL: SHA256SUMS or SHA256SUMS.asc missing" >&2; exit 1; }
G="$(mktemp -d)"; trap 'rm -rf "$G"' EXIT
gpg --homedir "$G" --batch --quiet --import "$KEYS/aeolus-release.asc" 2>/dev/null
# VALIDSIG <signing-subkey-fpr> ... <primary-fpr>: accept only the published key
ST="$(gpg --homedir "$G" --batch --status-fd 1 --verify SHA256SUMS.asc SHA256SUMS 2>/dev/null || true)"
echo "$ST" | grep -q '^\[GNUPG:\] GOODSIG ' || { echo "FAIL: SHA256SUMS.asc is not a good signature" >&2; exit 1; }
PRIMARY="$(echo "$ST" | awk '$2=="VALIDSIG"{print $NF}' | tr a-f A-F)"
[ "$PRIMARY" = "$EXPECT" ] || { echo "FAIL: signed by $PRIMARY, expected $EXPECT" >&2; exit 1; }
echo "OK: SHA256SUMS signed by $EXPECT"
N=0
while read -r H F; do
  F="${F#\*}"; [ -f "$F" ] || continue
  [ "$(sha256sum "$F" | cut -d' ' -f1)" = "$H" ] || { echo "FAIL: $F does not match SHA256SUMS" >&2; exit 1; }
  echo "OK: $F"; N=$((N+1))
done < SHA256SUMS
[ $N -gt 0 ] || { echo "FAIL: none of the files in SHA256SUMS is here" >&2; exit 1; }
