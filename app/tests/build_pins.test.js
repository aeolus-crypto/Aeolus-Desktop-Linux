'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');

const ROOT = path.join(__dirname, '..', '..');
const read = (p) => fs.readFileSync(path.join(ROOT, p), 'utf8');
function env() {
  const out = {};
  for (const l of read('linux/deps.env').split('\n')) {
    const m = /^([A-Z0-9_]+)=("?)(.*?)\2(\s+#.*)?$/.exec(l.trim());
    if (m) out[m[1]] = m[3];
  }
  return out;
}
const ver = (v) => v.split('.').map(Number);
const atLeast = (v, min) => { const a = ver(v), b = ver(min); for (let i = 0; i < b.length; i++) if ((a[i] || 0) !== b[i]) return (a[i] || 0) > b[i]; return true; };

test('every dependency is pinned by sha256 to https sources', () => {
  const e = env();
  for (const n of ['FFI', 'OPENSSL', 'LIBEVENT', 'TOR', 'ZLIB']) {
    assert.match(e[n + '_SHA256'] || '', /^[0-9a-f]{64}$/, n + ' sha256');
    assert.ok(e[n + '_FILE'] && e[n + '_VERSION'], n + ' file/version');
    const urls = (e[n + '_URLS'] || '').split(/\s+/).filter(Boolean);
    assert.ok(urls.length, n + ' urls');
    for (const u of urls) assert.match(u, /^https:\/\//, n + ' ' + u);
  }
});

test('security-relevant versions are current', () => {
  const e = env();
  assert.ok(atLeast(e.OPENSSL_VERSION, '3.5.10') && !e.OPENSSL_VERSION.startsWith('3.0.'), 'OpenSSL on a supported line');
  assert.ok(atLeast(e.TOR_VERSION, '0.4.9.18'), 'tor');
});

test('build image pinned by digest, apt from a snapshot, sources checked before use', () => {
  const e = env();
  assert.match(e.BUILD_IMAGE, /@sha256:[0-9a-f]{64}$/);
  assert.match(e.APT_SNAPSHOT, /^\d{8}T\d{6}Z$/);
  const s = read('linux/build_portable.sh');
  assert.ok(!/curl[^\n]*http:\/\//.test(s), 'no plain-http downloads');
  assert.match(s, /sha256sum -c/);
  assert.match(s, /SOURCE_DATE_EPOCH/);
  assert.match(s, /file-prefix-map/);
  assert.ok(!/apt-get install[^]*?lib(ssl|event)-dev/.test(s), 'no system copies of pinned libraries');
});

test('the engine is the pinned release, the header is its own, and test builds stay out of a release', () => {
  const crypto = require('crypto');
  assert.strictEqual(env().FFI_SHA256, '5fb27b9e518b199d24ae05c5e897b7880d6dee3f927e1da04cc6ab467cb90d2a');
  const h = fs.readFileSync(path.join(ROOT, 'engine', 'third_party', 'zephyr_wallet_ffi.h'));
  assert.match(h.toString(), /Version 0\.9\.5\./);
  assert.strictEqual(crypto.createHash('sha256').update(h).digest('hex'), '909cbc028d2da631130cff3eca4cf231dc441cd84bce3b848d43e58904fa0cdb');
  assert.match(read('engine/CMakeLists.txt'), /option\(AEOLUS_TEST_STAGENET [^\n]* OFF\)/);
  assert.ok(!/AEOLUS_TEST_STAGENET/.test(read('linux/build_portable.sh') + read('engine/build.sh') + read('linux/build_release.sh')));
  assert.ok(!fs.existsSync(path.join(ROOT, 'zephyr-engine', 'pins.env')));
});

test('no build outputs committed', () => {
  assert.ok(!fs.existsSync(path.join(ROOT, 'engine', 'build-jammy')), 'engine/build-jammy removed');
  assert.match(read('.gitignore'), /^linux\/work\/$/m);
});

test('electron-builder at 26.18+ with the tar fix', () => {
  const p = JSON.parse(read('app/package.json'));
  assert.ok(atLeast(p.devDependencies['electron-builder'], '26.18.0'));
  const lock = JSON.parse(read('app/package-lock.json'));
  const tar = lock.packages['node_modules/tar'];
  assert.ok(tar && atLeast(tar.version, '8.0.2'), 'tar > 8.0.1');
});

test('release signing and verification scripts exist and keys folder has no private key', () => {
  for (const f of ['linux/sign_release.sh', 'linux/verify_release.sh']) assert.ok(fs.statSync(path.join(ROOT, f)).mode & 0o100, f + ' executable');
  for (const f of fs.readdirSync(path.join(ROOT, 'linux', 'keys'))) {
    const t = fs.readFileSync(path.join(ROOT, 'linux', 'keys', f), 'utf8');
    assert.ok(!/PRIVATE KEY/.test(t), f + ' holds a private key');
  }
});

test('the release notes name the files of this version', () => {
  const v = 'v' + require('../package.json').version;
  const notes = fs.readFileSync(path.join(__dirname, '..', '..', 'linux', 'release-notes.md'), 'utf8');
  assert.deepStrictEqual([...new Set(notes.match(/v\d+\.\d+(\.\d+)?/g))], [v]);
  for (const f of ['amd64.deb', 'x86_64.AppImage', 'source.tar.gz']) assert.ok(notes.includes('Aeolus-Wallet-' + v + '-beta-' + f), f);
});
