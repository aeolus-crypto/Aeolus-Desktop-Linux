'use strict';
// The platform interface every desktop OS implements (platform/<os>.js). The rest of the app only
// uses this:
//
//   name                      'linux' | 'win32' | 'darwin'
//   paths.data, paths.tor     private data directory, tor data directory
//   torBinary()               absolute path of the tor binary, or null
//   helpers                   { name: absolute path } of extra helper programs (e.g. aeolus-winsec.exe)
//   secureBackend()           'keyring' | 'tpm' | 'secure-enclave' | 'weak'
//   seal(bytes) -> Buffer     encrypt bytes so only this user on this device can read them
//   unseal(Buffer) -> bytes
//   biometric.refresh()       -> Promise<boolean>   re-detect hardware + enrolment
//   biometric.available()     -> boolean
//   biometric.name            'Fingerprint' | 'Touch ID' | 'Windows Hello'
//   biometric.verify(reason, nativeWindowHandle) -> Promise<'ok'|'failed'|'cancelled'|'unavailable'|'invalidated'>
//            'ok' must mean the OS verified the user (Secure Enclave / TPM signature where there is one)
//   biometric.cancel()

function load(opts) {
  switch (process.platform) {
    case 'linux': return require('./linux').create(opts);
    default:
      throw new Error('No platform layer for ' + process.platform + ' yet (see platform/index.js)');
  }
}

module.exports = { load };
