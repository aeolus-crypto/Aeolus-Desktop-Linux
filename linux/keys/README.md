# Release public keys

Public keys only. The private keys stay offline with the release manager and must never be committed
or copied to a shared folder.

| File | What it is |
|---|---|
| `aeolus-release.asc` | GPG public key that signs `SHA256SUMS` (`SHA256SUMS.asc`). Publish it on the website and GitHub too. |
| `aeolus-release.fpr` | Its 40-hex-digit fingerprint, one line. `verify_release.sh` accepts only this key. |
| `aeolus-update-signing.pub.pem` | Ed25519 public key for `update.json.sig`. The same PEM goes into `app/src/main/update_key.js`. |

Until these are added, `sign_release.sh` refuses to run and the in-app update check stays off.
