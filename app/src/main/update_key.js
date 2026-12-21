'use strict';
// Public half of the Ed25519 key that signs update.json (linux/sign_release.sh). The private key stays
// offline with the release manager. Empty until the release key is set: the update check then stays off.
// Replace with the contents of aeolus-update-signing.pub.pem (also kept in linux/keys/).
module.exports = '';
