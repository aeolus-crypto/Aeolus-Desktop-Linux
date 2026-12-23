# Aeolus Wallet for Linux, BETA

**Support development:** Aeolus Wallet is free. If you'd like to tip the developer, send ZPH to:

```
ZEPHYR3E2UhHa4tqXWs3DBHpRbQBDrX8p4eK6F3R4iozWH4zBJeG2LicLtejgizbMW3tMvemM3X6iFTnsE61mSFrFnttJDVM5uR5D
```

A non-custodial Zephyr wallet for Linux desktops. It is an Electron app around `aeolus-engine`, a
small helper process built on the same Zephyr wallet engine as the Aeolus iOS app. It has PIN or
passphrase unlock, encrypted local storage, optional fingerprint unlock (fprintd), a fixed node
allowlist with TLS, and optional Tor.

| Folder | What it is |
|---|---|
| `zephyr-engine/` | The pinned Zephyr engine sources, patch layers and its C interface |
| `engine/` | `aeolus-engine`, the helper process over that interface |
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
sudo apt install build-essential cmake pkg-config git libboost-all-dev libssl-dev libsodium-dev \
  libunbound-dev libzmq3-dev libexpat1-dev libhidapi-dev libusb-1.0-0-dev libunwind-dev liblzma-dev \
  ccache tor patchelf python3
(cd zephyr-engine && ZIOS_BACKPORTS=1 scripts/setup_tree.sh && scripts/build_zephyr_desktop.sh)
engine/build.sh
cd app && npm ci && scripts/bundle_bin.sh
npm test
npm run dist:linux
```

## Run

```sh
cd app && npm start                         # from source
chmod +x Aeolus-Wallet-*.AppImage && ./Aeolus-Wallet-*.AppImage   # packaged
```
