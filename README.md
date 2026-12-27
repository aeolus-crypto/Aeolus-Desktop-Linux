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
own package is too old:

```sh
sudo apt install build-essential cmake curl tor patchelf python3
engine/build.sh                                  # fetches the pinned engine library
cd app && npm ci && scripts/bundle_bin.sh
npm test
npm run dist:linux
```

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
