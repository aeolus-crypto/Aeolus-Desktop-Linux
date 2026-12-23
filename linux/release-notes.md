Aeolus is a non-custodial desktop wallet for Zephyr. Your keys and seed phrase stay on your own computer, so only you control your funds.

This is v1.1 beta, and it's still being tested. Start with a small amount, write your seed phrase on paper, and never share it with anyone. If you lose your seed phrase, nobody can recover it for you.

**If you use v1.0, please update.** v1.0 could say a payment failed when it may have gone out, so you could pay twice. Your wallet and PIN carry over, but have your seed phrase at hand before you update.

## What's fixed
- A payment that may have gone out is now shown as uncertain, not as failed.
- Pasted amounts such as "0,500" keep their value.
- A swap can't change coins between the check and the review.
- Changing your PIN and setting up a wallet are safe if the app is interrupted.
- A long sync is saved as it runs, so closing the app no longer loses hours of it.
- Setup, locking, deleting and rescanning a wallet are safer, and a wallet made offline no longer misses early payments.
- The node and Tor choices you make are kept.
- The fingerprint that unlocks your screen no longer unlocks the wallet too.
- The app can use the keyring on more desktops, such as sway, LXQt and i3.

## Which file do I download?

For 64-bit Intel or AMD PCs.

- Ubuntu, Debian or Mint:
  Aeolus-Wallet-v1.1-beta-amd64.deb
  Install: sudo apt install ./Aeolus-Wallet-v1.1-beta-amd64.deb

- Other Linux:
  Aeolus-Wallet-v1.1-beta-x86_64.AppImage
  Run: chmod +x Aeolus-Wallet-v1.1-beta-x86_64.AppImage
  then: ./Aeolus-Wallet-v1.1-beta-x86_64.AppImage

- Source code, to compile it yourself (steps are in README.md):
  Aeolus-Wallet-v1.1-beta-source.tar.gz

## SHA-256
```
@SHA256SUMS@
```

## Support development

Aeolus Wallet is free. If you'd like to tip the developer, send ZPH to:
```
ZEPHYR3E2UhHa4tqXWs3DBHpRbQBDrX8p4eK6F3R4iozWH4zBJeG2LicLtejgizbMW3tMvemM3X6iFTnsE61mSFrFnttJDVM5uR5D
```
