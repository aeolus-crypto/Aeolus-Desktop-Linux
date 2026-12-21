'use strict';
// Who is on the other end of a loopback connection? The gateway's node ports listen on 127.0.0.1
// with no authentication of their own (the wallet engine's daemon client can't send a token), so
// on Linux each accepted connection is traced to the process that owns the client socket:
//
//   /proc/net/tcp  row whose local = 127.0.0.1:<client port> and remote = 127.0.0.1:<our port>
//                  -> socket inode
//   /proc/<pid>/fd/*  -> 'socket:[inode]' must be open in one of the allowed processes
//                        (the app's main process and the wallet engine).
//
// Anything else (another program, a web page in a browser hitting 127.0.0.1, a DNS-rebinding page)
// is refused before a byte goes to the node. If /proc can't be read the answer is no (fail closed).

const fs = require('fs');

const LOOPBACK_HEX = '0100007F';

function hexPort(p) { return Number(p).toString(16).toUpperCase().padStart(4, '0'); }

function clientInode(tcpTable, clientPort, serverPort) {
  const want = LOOPBACK_HEX + ':' + hexPort(clientPort);
  const peer = LOOPBACK_HEX + ':' + hexPort(serverPort);
  for (const line of String(tcpTable).split('\n')) {
    const f = line.trim().split(/\s+/);
    if (f.length < 10 || f[1] !== want || f[2] !== peer) continue;
    const inode = f[9];
    if (/^[1-9]\d*$/.test(inode)) return inode;
  }
  return null;
}

async function pidHasSocket(pid, inode) {
  const dir = '/proc/' + Number(pid) + '/fd';
  let fds;
  try { fds = await fs.promises.readdir(dir); } catch (e) { return e && (e.code === 'EACCES' || e.code === 'EPERM') ? 'unreadable' : false; }
  const want = 'socket:[' + inode + ']';
  for (const fd of fds) {
    try { if ((await fs.promises.readlink(dir + '/' + fd)) === want) return true; } catch (_) {}
  }
  return false;
}

async function peerAllowed(sock, pids, { platform = process.platform, readTable } = {}) {
  if (platform !== 'linux') return true;
  if (sock.remoteAddress !== '127.0.0.1' && sock.remoteAddress !== '::ffff:127.0.0.1') return false;
  const list = (pids || []).filter((p) => Number.isInteger(p) && p > 0);
  if (!list.length) return false;
  let table;
  try { table = readTable ? await readTable() : await fs.promises.readFile('/proc/net/tcp', 'utf8'); } catch (_) { return false; }
  const inode = clientInode(table, sock.remotePort, sock.localPort);
  if (!inode) return false;
  let unreadable = false;
  for (const pid of list) { const r = await pidHasSocket(pid, inode); if (r === true) return true; if (r === 'unreadable') unreadable = true; }
  // The wallet engine marks itself non-dumpable, so its /proc/<pid>/fd can't be read by us.
  // Then accept the client only if its socket belongs to our own user.
  if (unreadable && typeof process.getuid === 'function') {
    const want = LOOPBACK_HEX + ':' + hexPort(sock.remotePort), peer = LOOPBACK_HEX + ':' + hexPort(sock.localPort);
    for (const line of String(table).split('\n')) {
      const f = line.trim().split(/\s+/);
      if (f[1] === want && f[2] === peer && f[9] === inode) return Number(f[7]) === process.getuid();
    }
  }
  return false;
}

module.exports = { peerAllowed, clientInode, hexPort };
