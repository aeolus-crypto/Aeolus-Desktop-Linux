'use strict';
// Release signing (linux/sign_release.sh, linux/verify_release.sh) with throwaway keys: a signed release
// verifies with only the public keys, and any tampered file, checksum list, manifest or foreign key fails.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync, spawnSync } = require('child_process');

const LINUX = path.join(__dirname, '..', '..', 'linux');
const has = (c) => spawnSync('sh', ['-c', 'command -v ' + c]).status === 0;
const skip = !(has('gpg') && has('openssl')) && 'needs gpg and openssl';

function setup() {
  const t = fs.mkdtempSync(path.join(os.tmpdir(), 'aeolus-sign-'));
  const gh = path.join(t, 'gnupg'); fs.mkdirSync(gh, { mode: 0o700 });
  const env = { ...process.env, GNUPGHOME: gh };
  const newKey = (uid) => {
    execFileSync('gpg', ['--batch', '--passphrase', '', '--quick-gen-key', uid, 'ed25519', 'sign', 'never'], { env, stdio: 'ignore' });
    return execFileSync('gpg', ['--batch', '--with-colons', '--list-keys', uid], { env }).toString()
      .split('\n').find((l) => l.startsWith('fpr:')).split(':')[9];
  };
  const fpr = newKey('Aeolus Test <test@example.invalid>');
  const keys = path.join(t, 'keys'); fs.mkdirSync(keys);
  fs.writeFileSync(path.join(keys, 'aeolus-release.asc'), execFileSync('gpg', ['--batch', '--armor', '--export', fpr], { env }));
  fs.writeFileSync(path.join(keys, 'aeolus-release.fpr'), fpr + '\n');
  const upd = path.join(t, 'update.pem');
  execFileSync('openssl', ['genpkey', '-algorithm', 'ed25519', '-out', upd]);
  execFileSync('openssl', ['pkey', '-in', upd, '-pubout', '-out', path.join(keys, 'aeolus-update-signing.pub.pem')]);
  const dist = path.join(t, 'dist'); fs.mkdirSync(dist);
  fs.writeFileSync(path.join(dist, 'Aeolus-Desktop-v1.0.1-x86_64.AppImage'), 'appimage bytes');
  fs.writeFileSync(path.join(dist, 'aeolus-wallet_1.0.1_amd64.deb'), 'deb bytes');
  return { t, env, fpr, keys, upd, dist, newKey };
}
const sign = (s, extraEnv = {}) => spawnSync(path.join(LINUX, 'sign_release.sh'),
  [s.dist, '--version', '1.0.1', '--seq', '2', '--url', 'https://github.com/aeolus-crypto/x/releases/tag/v1.0.1', '--security'],
  { env: { ...s.env, GPG_KEY: s.fpr, UPDATE_KEY: s.upd, KEYS_DIR: s.keys, ...extraEnv } });
const verify = (s, dir) => spawnSync(path.join(LINUX, 'verify_release.sh'), [dir || s.dist, s.keys], { env: s.env });

test('signed release verifies from a clean folder with only the public keys', { skip }, () => {
  const s = setup();
  const r = sign(s);
  assert.strictEqual(r.status, 0, r.stderr.toString());
  for (const f of ['SHA256SUMS', 'SHA256SUMS.asc', 'update.json', 'update.json.sig']) assert.ok(fs.existsSync(path.join(s.dist, f)), f);
  const m = JSON.parse(fs.readFileSync(path.join(s.dist, 'update.json')));
  assert.strictEqual(m.files.length, 1); assert.strictEqual(m.seq, 2);
  const clean = fs.mkdtempSync(path.join(os.tmpdir(), 'aeolus-clean-'));
  for (const f of fs.readdirSync(s.dist)) fs.copyFileSync(path.join(s.dist, f), path.join(clean, f));
  const v = spawnSync(path.join(LINUX, 'verify_release.sh'), [clean, s.keys], { env: { ...process.env, GNUPGHOME: fs.mkdtempSync(path.join(os.tmpdir(), 'g-')) } });
  assert.strictEqual(v.status, 0, v.stderr.toString());
  const { verifyManifest } = require('../src/main/update');
  const ok = verifyManifest(fs.readFileSync(path.join(s.dist, 'update.json')), fs.readFileSync(path.join(s.dist, 'update.json.sig')),
    fs.readFileSync(path.join(s.keys, 'aeolus-update-signing.pub.pem'), 'utf8'), { currentVersion: '1.0.0' });
  assert.strictEqual(ok.update, true);
});

test('tampered AppImage, SHA256SUMS or update.json fails verification', { skip }, () => {
  const s = setup();
  assert.strictEqual(sign(s).status, 0);
  const tamper = (f, fn) => { const p = path.join(s.dist, f); const o = fs.readFileSync(p); fn(p); const r = verify(s); fs.writeFileSync(p, o); return r; };
  assert.notStrictEqual(tamper('Aeolus-Desktop-v1.0.1-x86_64.AppImage', (p) => fs.appendFileSync(p, 'x')).status, 0);
  assert.notStrictEqual(tamper('SHA256SUMS', (p) => fs.writeFileSync(p, fs.readFileSync(p, 'utf8').replace(/^./, (c) => (c === '0' ? '1' : '0')))).status, 0);
  assert.notStrictEqual(tamper('update.json', (p) => fs.writeFileSync(p, fs.readFileSync(p, 'utf8').replace(/"seq": ?2/, '"seq": 3'))).status, 0);
  assert.notStrictEqual(tamper('SHA256SUMS.asc', (p) => fs.unlinkSync(p)).status, 0);
  assert.strictEqual(verify(s).status, 0);
});

test('a signature by any other GPG key is refused, and signing with it is refused', { skip }, () => {
  const s = setup();
  const other = s.newKey('Mallory <m@example.invalid>');
  assert.notStrictEqual(sign(s, { GPG_KEY: other }).status, 0);
  assert.strictEqual(sign(s).status, 0);
  execFileSync('gpg', ['--batch', '--yes', '--armor', '--detach-sign', '--local-user', other + '!', '-o', path.join(s.dist, 'SHA256SUMS.asc'), path.join(s.dist, 'SHA256SUMS')], { env: s.env });
  // the verifier imports only the published key, so the foreign signature can't be checked: fail
  assert.notStrictEqual(verify(s).status, 0);
});
