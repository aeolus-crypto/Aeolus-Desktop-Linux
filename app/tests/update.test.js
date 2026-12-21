'use strict';
// Signed update manifest (src/main/update.js): only a correctly signed, fresh, non-rollback manifest for
// this app is accepted. Uses a throwaway Ed25519 key made per run.
const test = require('node:test');
const assert = require('node:assert');
const crypto = require('crypto');
const { verifyManifest, checkForUpdate, compareVersions } = require('../src/main/update');

const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
const PUB = publicKey.export({ type: 'spki', format: 'pem' });
const NOW = Date.parse('2026-12-20T00:00:00Z');

function manifest(over = {}) {
  return {
    schema: 1, app: 'aeolus-wallet-desktop', channel: 'stable', version: '1.0.1', seq: 5,
    released: '2026-12-19T00:00:00Z', expires: '2027-03-19T00:00:00Z',
    url: 'https://github.com/aeolus-crypto/aeolus-wallet-desktop/releases/tag/v1.0.1',
    files: [{ name: 'Aeolus-Desktop-v1.0.1-x86_64.AppImage', sha256: 'a'.repeat(64) }],
    security: true, notes: 'fixes', ...over,
  };
}
function signed(m, key = privateKey) {
  const json = Buffer.from(JSON.stringify(m));
  return { json, sig: crypto.sign(null, json, key) };
}
const opts = { currentVersion: '1.0.0', lastSeq: 0, now: NOW };

test('a valid signed newer manifest is accepted', () => {
  const { json, sig } = signed(manifest());
  const r = verifyManifest(json, sig, PUB, opts);
  assert.strictEqual(r.update, true);
  assert.strictEqual(r.manifest.version, '1.0.1');
});

test('same or older version verifies but is not an update', () => {
  for (const v of ['1.0.0', '0.9.9']) {
    const { json, sig } = signed(manifest({ version: v }));
    assert.strictEqual(verifyManifest(json, sig, PUB, opts).update, false);
  }
});

test('tampered manifest is refused', () => {
  const { json, sig } = signed(manifest());
  const bad = Buffer.from(json.toString().replace('1.0.1', '9.9.9'));
  assert.throws(() => verifyManifest(bad, sig, PUB, opts), /bad signature/);
});

test('missing, short or foreign-key signature is refused', () => {
  const { json, sig } = signed(manifest());
  assert.throws(() => verifyManifest(json, Buffer.alloc(0), PUB, opts), /signature length/);
  assert.throws(() => verifyManifest(json, sig.subarray(0, 63), PUB, opts), /signature length/);
  const other = crypto.generateKeyPairSync('ed25519').privateKey;
  assert.throws(() => verifyManifest(json, signed(manifest(), other).sig, PUB, opts), /bad signature/);
  assert.throws(() => verifyManifest(json, sig, '', opts), /no update key/);
});

test('rollback to an older seq is refused', () => {
  const { json, sig } = signed(manifest({ seq: 4 }));
  assert.throws(() => verifyManifest(json, sig, PUB, { ...opts, lastSeq: 5 }), /rollback/);
  assert.doesNotThrow(() => verifyManifest(json, sig, PUB, { ...opts, lastSeq: 4 }));
});

test('expired (frozen) manifest is refused', () => {
  const { json, sig } = signed(manifest({ expires: '2026-12-01T00:00:00Z' }));
  assert.throws(() => verifyManifest(json, sig, PUB, opts), /expired/);
});

test('signed but malformed fields are refused', () => {
  const cases = [
    [{ app: 'other' }, /another app/], [{ schema: 2 }, /schema/], [{ channel: 'beta' }, /channel/],
    [{ version: '1.0' }, /version/], [{ version: '1.0.1-rc1' }, /version/], [{ seq: 0 }, /seq/],
    [{ url: 'http://github.com/x' }, /url/], [{ url: 'https://evil.example/x' }, /url/],
    [{ url: 'https://user@github.com/x' }, /url/], [{ files: [] }, /files/],
    [{ files: [{ name: '../x', sha256: 'a'.repeat(64) }] }, /file name/],
    [{ files: [{ name: 'x', sha256: 'zz' }] }, /sha256/], [{ expires: 'soon' }, /expires/],
  ];
  for (const [over, re] of cases) {
    const { json, sig } = signed(manifest(over));
    assert.throws(() => verifyManifest(json, sig, PUB, opts), re, JSON.stringify(over));
  }
  const notJson = Buffer.from('not json');
  assert.throws(() => verifyManifest(notJson, crypto.sign(null, notJson, privateKey), PUB, opts), /JSON/);
});

test('checkForUpdate fetches manifest and .sig and never throws', async () => {
  const { json, sig } = signed(manifest());
  const seen = [];
  const fetchBytes = async (u) => { seen.push(u); return u.endsWith('.sig') ? sig : json; };
  const r = await checkForUpdate({ fetchBytes, publicKeyPem: PUB, currentVersion: '1.0.0', url: 'https://github.com/a/b/update.json', now: NOW });
  assert.deepStrictEqual(seen.sort(), ['https://github.com/a/b/update.json', 'https://github.com/a/b/update.json.sig']);
  assert.strictEqual(r.ok, true); assert.strictEqual(r.update, true);
  const r2 = await checkForUpdate({ fetchBytes: async () => { throw new Error('offline'); }, publicKeyPem: PUB, currentVersion: '1.0.0' });
  assert.deepStrictEqual(r2, { ok: false, error: 'offline' });
});

test('compareVersions', () => {
  assert.strictEqual(compareVersions('1.0.10', '1.0.9'), 1);
  assert.strictEqual(compareVersions('1.0', '1.0.0'), 0);
  assert.strictEqual(compareVersions('1.0.0', '1.1.0'), -1);
});
