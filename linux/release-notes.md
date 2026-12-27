# Aeolus Wallet for Linux v1.4.0 BETA

Aeolus is a non-custodial desktop wallet for Zephyr. Your keys and seed phrase stay on your own computer, so only you control your funds. Send, receive and swap from your desktop.

**This is BETA software and still being tested.** Start with a small amount and write your seed phrase on paper. Never share it. If you lose it, nobody can recover it.

## What's new in v1.4.0
**A new wallet engine**, the same one the Aeolus phone apps already use.

**What happens after the update**
- Enter your PIN or passphrase the first time you open the app. A fingerprint is not enough this once.
- Your wallet is then scanned one time. This can take a few minutes, or much longer if your wallet is old or you use Tor. You can lock or close the app, the scan goes on where it stopped.
- Until the scan is finished you see your last known balance, and you can't send or swap.
- If the app says that your balance is lower than before the scan, use Rescan in Settings and choose an earlier block. Your coins are not lost.
- Your coins, your addresses, your seed phrase and your PIN stay the same. The files of the old version stay on your computer until you delete the wallet.
- Have your seed phrase on paper before you update, as always.

**Good to know**
- An incoming payment shows up once it is in a block, about two minutes after it was sent, no longer before.
- If a node refuses a payment or does not answer, the app says that it may have gone out. Your coins are free again after about 20 minutes if it did not.
- The setting "History from Wallet Records" is gone, the history always comes from the wallet now.

## Which file do I download?
For 64-bit Intel or AMD PCs with Ubuntu 22.04, Debian 12, Mint 21, Fedora 35 or newer, the same as before.
- **Ubuntu, Debian or Mint:** Aeolus-Wallet-v1.4.0-beta-amd64.deb
- **Other Linux:** Aeolus-Wallet-v1.4.0-beta-x86_64.AppImage
- **Source code:** Aeolus-Wallet-v1.4.0-beta-source.tar.gz

## SHA-256
```
@SHA256SUMS@
```

## Support development
Aeolus Wallet is free. If you'd like to tip the developer, send ZPH to:
```
ZEPHYR3E2UhHa4tqXWs3DBHpRbQBDrX8p4eK6F3R4iozWH4zBJeG2LicLtejgizbMW3tMvemM3X6iFTnsE61mSFrFnttJDVM5uR5D
```
