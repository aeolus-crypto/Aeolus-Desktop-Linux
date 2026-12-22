'use strict';

function load(opts) {
  switch (process.platform) {
    case 'linux': return require('./linux').create(opts);
    default:
      throw new Error('No platform layer for ' + process.platform + ' yet (see platform/index.js)');
  }
}

module.exports = { load };
