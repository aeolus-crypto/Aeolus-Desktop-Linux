'use strict';
// Linux platform layer.
//  - seal/unseal: Electron safeStorage, i.e. the desktop's keyring (GNOME Keyring / libsecret or
//    KWallet). The app's master key is only ever stored sealed by it.
//  - biometric: fingerprint through fprintd (the standard Linux fingerprint service), the same
//    service the login screen and sudo use. The finger never leaves fprintd; we only get
//    "verify-match". Linux has no hardware key bound to a fingerprint, so a match arms a one-time,
//    short-lived grant inside the app (as the iOS Face ID grant does), never a stored key.
//  - paths: tor binary (bundled, else the system's), helper programs.

const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFile, spawn } = require('child_process');

function which(cmd) {
  for (const dir of (process.env.PATH || '/usr/bin:/bin').split(':')) {
    const p = path.join(dir, cmd);
    try { fs.accessSync(p, fs.constants.X_OK); return p; } catch (_) {}
  }
  for (const p of ['/usr/bin/' + cmd, '/usr/sbin/' + cmd, '/usr/local/bin/' + cmd]) {
    try { fs.accessSync(p, fs.constants.X_OK); return p; } catch (_) {}
  }
  return null;
}

function create({ app, safeStorage, resourcesBin }) {
  const user = os.userInfo().username;
  let fpAvailable = false;
  let current = null;   // running fprintd-verify

  const platform = {
    name: 'linux',

    paths: {
      data: app.getPath('userData'),
      tor: path.join(app.getPath('userData'), 'tor'),
    },

    torBinary() {
      const bundled = path.join(resourcesBin, 'tor');
      try { fs.accessSync(bundled, fs.constants.X_OK); return bundled; } catch (_) {}
      return which('tor');
    },

    helpers: {},

    secureBackend() {
      if (!safeStorage.isEncryptionAvailable()) return 'weak';
      const b = typeof safeStorage.getSelectedStorageBackend === 'function' ? safeStorage.getSelectedStorageBackend() : 'unknown';
      return b === 'basic_text' ? 'weak' : 'keyring';
    },

    seal(buf) {
      // A real keyring is required: never Chromium's fixed-key "basic_text" fallback.
      if (platform.secureBackend() !== 'keyring') throw new Error('A system keyring is required (GNOME Keyring or KWallet)');
      return safeStorage.encryptString(Buffer.from(buf).toString('base64'));
    },

    unseal(blob) {
      const s = safeStorage.decryptString(Buffer.from(blob));
      return Buffer.from(s, 'base64');
    },

    biometric: {
      name: 'Fingerprint',

      refresh() {
        return new Promise((resolve) => {
          const list = which('fprintd-list');
          if (!list || !which('fprintd-verify')) { fpAvailable = false; return resolve(false); }
          execFile(list, [user], { timeout: 5000 }, (err, out) => {
            fpAvailable = !err && /finger/i.test(out) && !/no fingers enrolled|No devices available/i.test(out);
            resolve(fpAvailable);
          });
        });
      },

      available() { return fpAvailable; },

      verify(reason, _windowHandle) {
        return new Promise((resolve) => {
          const bin = which('fprintd-verify');
          if (!bin || !fpAvailable) return resolve('unavailable');
          if (current) { try { current.kill(); } catch (_) {} }
          const p = spawn(bin, [user], { stdio: ['ignore', 'pipe', 'pipe'] });
          current = p;
          let out = '';
          const timer = setTimeout(() => { try { p.kill(); } catch (_) {} }, 30_000);
          p.stdout.on('data', (d) => { out += d; });
          p.stderr.on('data', (d) => { out += d; });
          p.on('error', () => { clearTimeout(timer); current = null; resolve('unavailable'); });
          p.on('exit', (code, sig) => {
            clearTimeout(timer);
            if (current === p) current = null;
            if (/verify-match/.test(out) && code === 0) return resolve('ok');
            if (sig) return resolve('cancelled');
            resolve('failed');
          });
        });
      },

      cancel() { if (current) { try { current.kill(); } catch (_) {} current = null; } },
    },
  };
  return platform;
}

module.exports = { create };
