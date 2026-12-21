'use strict';
// Signed update check. The app never downloads or runs an update itself: it fetches a small manifest,
// checks its Ed25519 signature against the public key built into the app (update_key.js), and if a newer
// version is published it shows a notification that links to the release page. The user downloads the
// AppImage there and checks it with the GPG-signed SHA256SUMS.
//
// Release side (linux/sign_release.sh): update.json + update.json.sig, where update.json.sig is the raw
// 64-byte Ed25519 signature over the exact bytes of update.json.
//
// update.json:
//   { "schema": 1, "app": "aeolus-wallet-desktop", "channel": "stable", "version": "1.0.1", "seq": 7,
//     "released": "2026-12-21T00:00:00Z", "expires": "2027-03-21T00:00:00Z",
//     "url": "https://github.com/aeolus-crypto/...", "files": [{ "name": "...AppImage", "sha256": "<hex>" }],
//     "security": true, "notes": "..." }
//
// Refused: a bad, missing or wrong-length signature; another app, schema or channel; seq below the highest
// seq seen before (rollback to an older signed manifest); expires in the past (a frozen, stale manifest);
// a url that is not https on github.com; malformed versions or hashes.
//
// Pure Node: no Electron import, so tests can load it directly.

const crypto = require('crypto');

const APP_ID = 'aeolus-wallet-desktop';
const SCHEMA = 1;
const MANIFEST_URL = 'https://github.com/aeolus-crypto/aeolus-wallet-desktop/releases/latest/download/update.json';
const MAX_BYTES = 64 * 1024;
const URL_HOSTS = new Set(['github.com']);
const VERSION_RE = /^(0|[1-9]\d{0,5})\.(0|[1-9]\d{0,5})\.(0|[1-9]\d{0,5})$/;

function parseVersion(v) {
  const m = VERSION_RE.exec(String(v));
  if (!m) throw new Error('bad version: ' + String(v).slice(0, 40));
  return [Number(m[1]), Number(m[2]), Number(m[3])];
}

function compareVersions(a, b) {
  const norm = (v) => { const s = String(v).split('-')[0].split('.'); while (s.length < 3) s.push('0'); return s.join('.'); };
  const x = parseVersion(norm(a)), y = parseVersion(norm(b));
  for (let i = 0; i < 3; i++) if (x[i] !== y[i]) return x[i] < y[i] ? -1 : 1;
  return 0;
}

function publicKeyFrom(pem) {
  const key = crypto.createPublicKey(pem);
  if (key.asymmetricKeyType !== 'ed25519') throw new Error('update key is not Ed25519');
  return key;
}

function isoTime(s, field) {
  const t = Date.parse(s);
  if (typeof s !== 'string' || !Number.isFinite(t)) throw new Error('bad ' + field);
  return t;
}

function verifyManifest(jsonBuf, sigBuf, publicKeyPem, opts = {}) {
  const { currentVersion, lastSeq = 0, now = Date.now() } = opts;
  if (!Buffer.isBuffer(jsonBuf) || !jsonBuf.length || jsonBuf.length > MAX_BYTES) throw new Error('bad manifest size');
  if (!Buffer.isBuffer(sigBuf) || sigBuf.length !== 64) throw new Error('bad signature length');
  if (!publicKeyPem) throw new Error('no update key built in');
  if (!crypto.verify(null, jsonBuf, publicKeyFrom(publicKeyPem), sigBuf)) throw new Error('bad signature');

  let m;
  try { m = JSON.parse(jsonBuf.toString('utf8')); } catch (_) { throw new Error('manifest is not JSON'); }
  if (!m || typeof m !== 'object' || Array.isArray(m)) throw new Error('manifest is not an object');
  if (m.schema !== SCHEMA) throw new Error('unknown schema');
  if (m.app !== APP_ID) throw new Error('manifest is for another app');
  if (m.channel !== 'stable') throw new Error('unknown channel');
  parseVersion(m.version);
  if (!Number.isSafeInteger(m.seq) || m.seq < 1) throw new Error('bad seq');
  if (m.seq < lastSeq) throw new Error('rollback: seq ' + m.seq + ' is older than ' + lastSeq);
  isoTime(m.released, 'released');
  if (isoTime(m.expires, 'expires') <= now) throw new Error('manifest expired');
  let u;
  try { u = new URL(m.url); } catch (_) { throw new Error('bad url'); }
  if (u.protocol !== 'https:' || !URL_HOSTS.has(u.hostname) || u.username || u.password || u.port) throw new Error('url not allowed');
  if (!Array.isArray(m.files) || !m.files.length) throw new Error('no files');
  for (const f of m.files) {
    if (!f || typeof f.name !== 'string' || !/^[A-Za-z0-9._-]{1,128}$/.test(f.name)) throw new Error('bad file name');
    if (typeof f.sha256 !== 'string' || !/^[0-9a-f]{64}$/.test(f.sha256)) throw new Error('bad sha256');
  }
  if (m.notes !== undefined && (typeof m.notes !== 'string' || m.notes.length > 2000)) throw new Error('bad notes');
  if (m.security !== undefined && typeof m.security !== 'boolean') throw new Error('bad security flag');

  const update = currentVersion ? compareVersions(m.version, currentVersion) > 0 : false;
  return { update, manifest: m };
}

// fetchBytes(url) -> Promise<Buffer>: supplied by the caller (main.js uses a dedicated Electron session
// that follows the Tor setting). Never throws: returns { ok, update, manifest } or { ok: false, error }.
async function checkForUpdate({ fetchBytes, publicKeyPem, currentVersion, lastSeq = 0, url = MANIFEST_URL, now }) {
  try {
    const [json, sig] = await Promise.all([fetchBytes(url), fetchBytes(url + '.sig')]);
    const r = verifyManifest(json, sig, publicKeyPem, { currentVersion, lastSeq, now });
    return { ok: true, ...r };
  } catch (e) {
    return { ok: false, error: String((e && e.message) || e) };
  }
}

module.exports = { verifyManifest, checkForUpdate, compareVersions, MANIFEST_URL, APP_ID };
