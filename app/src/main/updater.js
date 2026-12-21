'use strict';
// Runs the signed update check (update.js) in the packaged app: 2 minutes after start, then daily.
// It uses its own in-memory session, so it is not subject to the page's request filter, and it follows the
// Tor setting: in "All traffic" mode it goes through Tor or is skipped while Tor is down, never direct.
// Settings keys (sealed settings store): update_check (false turns it off), update_seq (highest verified
// manifest seq, the rollback floor), update_notified (last version the user was told about).
const { app, session, Notification, shell } = require('electron');
const { checkForUpdate } = require('./update');
const UPDATE_KEY = require('./update_key');

const FIRST_DELAY = 2 * 60_000;
const INTERVAL = 24 * 60 * 60_000;
const MAX_BYTES = 64 * 1024;

function startUpdateChecks({ ctx, icon, log }) {
  if (!app.isPackaged || !UPDATE_KEY) return;   // no key built in: nothing to verify against, so no check
  const ses = session.fromPartition('aeolus-update');
  ses.setPermissionRequestHandler((wc, perm, cb) => cb(false));

  async function fetchBytes(url) {
    const r = await ses.fetch(url, { redirect: 'follow', cache: 'no-store', credentials: 'omit' });
    if (!r.ok) throw new Error('HTTP ' + r.status);
    const len = Number(r.headers.get('content-length') || 0);
    if (len > MAX_BYTES) throw new Error('too large');
    const b = Buffer.from(await r.arrayBuffer());
    if (b.length > MAX_BYTES) throw new Error('too large');
    return b;
  }

  async function once() {
    try {
      if (ctx.sget('update_check') === false) return;
      if (ctx.torMode() === 'all') {
        if (!ctx.tor.socksPort) { log('update check skipped: Tor not ready'); return; }
        await ses.setProxy({ proxyRules: 'socks5://127.0.0.1:' + ctx.tor.socksPort });
      } else {
        await ses.setProxy({ mode: 'direct' });
      }
      const lastSeq = Number(ctx.sget('update_seq')) || 0;
      const r = await checkForUpdate({ fetchBytes, publicKeyPem: UPDATE_KEY, currentVersion: app.getVersion(), lastSeq });
      if (!r.ok) { log('update check: ' + r.error); return; }
      const m = r.manifest;
      if (m.seq > lastSeq) ctx.settings.set('update_seq', m.seq);
      if (!r.update || ctx.sget('update_notified') === m.version) return;
      ctx.settings.set('update_notified', m.version);
      log('update available: ' + m.version);
      if (!Notification.isSupported()) return;
      const n = new Notification({
        title: m.security ? 'Aeolus Wallet: security update' : 'Aeolus Wallet: update available',
        body: 'Version ' + m.version + ' is available. Click to open the release page.',
        icon,
      });
      n.on('click', () => shell.openExternal(m.url));
      n.show();
    } catch (e) {
      log('update check failed: ' + ((e && e.message) || e));
    }
  }
  setTimeout(once, FIRST_DELAY).unref();
  setInterval(once, INTERVAL).unref();
}

module.exports = { startUpdateChecks };
