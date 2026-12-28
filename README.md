# Aeolus Wallet for Linux, BETA

**Support development:** Aeolus Wallet is free. If you'd like to tip the developer, send ZPH to:

```
ZEPHYR3E2UhHa4tqXWs3DBHpRbQBDrX8p4eK6F3R4iozWH4zBJeG2LicLtejgizbMW3tMvemM3X6iFTnsE61mSFrFnttJDVM5uR5D
```

A non-custodial Zephyr wallet for Linux desktops. It is an Electron app around `aeolus-engine`, a
small helper process around zephyr-wallet-ffi, the Zephyr wallet engine that the Aeolus phone apps use too. It has PIN or
passphrase unlock, encrypted local storage, optional fingerprint unlock (fprintd), a fixed node
allowlist with TLS, and optional Tor.

| Folder | What it is |
|---|---|
| `engine/` | `aeolus-engine`, the helper process that holds the keys. It links the pinned zephyr-wallet-ffi release, see `linux/deps.env` |
| `app/` | The Electron app: main process, security core, page, tests and packaging config |
| `linux/` | Portable, reproducible release build (Docker), signing and verification scripts |

## Build

Release build, from a clean checkout or the downloaded source code. It needs internet access, git, curl, python3, Node.js 22.12 or newer
with npm, and Docker that your user can run (`sudo usermod -aG docker $USER`, then sign in again):

```sh
linux/build_release.sh      # engine + tor in Docker, then tests, then app/dist/*.AppImage and *.deb
```

Development build on Ubuntu 24.04 / Debian 13. Install Node.js 22.12 or newer from nodejs.org first; Ubuntu's
own package is too old. `FFI_DIR` may name an unpacked zephyr-wallet-ffi release to use instead of fetching it:

```sh
sudo apt install build-essential cmake curl tor patchelf python3
engine/build.sh                                  # fetches the pinned engine library
cd app && npm ci && scripts/bundle_bin.sh
npm test
npm run dist:linux
```

## Where the pinned hashes come from

`linux/deps.env` names every archive with its sha256; the build stops at a mismatch.

- OpenSSL: upstream signature, GPG key B146 647E 45A7 B339 47AB 226B 2A2C 87D1 6169 2D40 from Ubuntu's signed source package.
- zephyr-wallet-ffi: `SHA256SUMS.asc` of the release, GPG key 31DA 39AB 43E0 CA67 F1F3 A661 BA2A FF22 DF8A 4A13.
- libevent and tor: identical to Ubuntu's source archives, listed in its signed Sources index.

## Test against a real node

`app/tests/real` runs the app's main process with the real engine on a private stagenet (`zephyrd-rs` from
git.parnote.org/zephyr-ng/zephyr-rs). It needs a helper built with `-DAEOLUS_TEST_STAGENET=ON`, which a release never has:

```sh
ZEPHYRD_RS_BIN=... AEOLUS_TEST_ENGINE=... node --test --test-force-exit app/tests/real/*.test.js
```

## Run

```sh
cd app && npm start                         # from source
chmod +x Aeolus-Wallet-*.AppImage && ./Aeolus-Wallet-*.AppImage   # packaged
```
