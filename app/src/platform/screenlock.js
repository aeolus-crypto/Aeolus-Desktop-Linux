'use strict';

const { spawn } = require('child_process');
const readline = require('readline');

const WATCHES = [
  ['--system', 'org.freedesktop.login1'],
  ['--session', 'org.gnome.ScreenSaver'],
  ['--session', 'org.freedesktop.ScreenSaver'],
  ['--session', 'org.cinnamon.ScreenSaver'],
  ['--session', 'org.mate.ScreenSaver'],
  ['--session', 'org.xfce.ScreenSaver'],
];

/** True if a gdbus monitor line means "the screen is locking". */
function isLockLine(line) {
  const s = String(line);
  if (/\.Session\.Lock \(\)/.test(s)) return true;
  if (/'LockedHint': <true>/.test(s)) return true;
  if (/\.ScreenSaver\.ActiveChanged \(true,?\)/.test(s)) return true;
  return false;
}

function watchScreenLock(onLock, { log = () => {}, gdbus = 'gdbus' } = {}) {
  if (process.platform !== 'linux') return { stop() {} };
  const procs = [];
  let stopped = false;
  for (const [bus, dest] of WATCHES) {
    let p;
    try {
      p = spawn(gdbus, ['monitor', bus, '--dest', dest], {
        stdio: ['ignore', 'pipe', 'ignore'],
        env: { PATH: process.env.PATH || '/usr/bin:/bin', DBUS_SESSION_BUS_ADDRESS: process.env.DBUS_SESSION_BUS_ADDRESS || '', XDG_RUNTIME_DIR: process.env.XDG_RUNTIME_DIR || '', LANG: 'C.UTF-8' },
      });
    } catch (_) { continue; }
    p.on('error', (e) => log('screen-lock watch ' + dest + ' failed (' + e.code + ')'));   // gdbus not installed
    p.on('exit', (code) => { if (!stopped && code) log('screen-lock watch ' + dest + ' ended (' + code + ')'); });
    readline.createInterface({ input: p.stdout }).on('line', (l) => { if (isLockLine(l)) onLock(dest); });
    procs.push(p);
  }
  return { stop() { stopped = true; procs.forEach((p) => { try { p.kill(); } catch (_) {} }); } };
}

module.exports = { watchScreenLock, isLockLine };
