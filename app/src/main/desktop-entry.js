'use strict';
// AppImage menu entry. Launchers (AppImageLauncher, "add to menu") often point the menu's
// Icon= at the AppImage's temporary mount, which is gone after a reboot, so the menu shows
// a gear. On each start from an AppImage we copy the icon to ~/.local/share/icons and
// make sure a menu entry with that stable path exists. Never throws.
const fs = require('fs');
const os = require('os');
const path = require('path');

const ID = 'aeolus-wallet';
// Not the .deb's entry name: a user entry with that name would hide it, also after the AppImage is gone.
const ENTRY = ID + '-appimage.desktop';
const NAME = 'Aeolus Wallet';
const COMMENT = 'Non-custodial solution';

// Exec= values are unescaped twice: once as a string, once as a quoted argument. A literal % is doubled.
function quoteExec(s) { return '"' + s.replace(/(["\\`$])/g, '\\$1').replace(/\\/g, '\\\\').replace(/%/g, '%%') + '"'; }

function install(iconSrc) {
  try {
    const appimage = process.env.APPIMAGE;
    if (process.platform !== 'linux' || !appimage || !fs.existsSync(appimage) || !fs.existsSync(iconSrc)) return;
    const data = process.env.XDG_DATA_HOME || path.join(os.homedir(), '.local', 'share');
    const iconDir = path.join(data, 'icons', 'hicolor', '512x512', 'apps');
    fs.mkdirSync(iconDir, { recursive: true });
    const icon = path.join(iconDir, ID + '.png');
    const src = fs.readFileSync(iconSrc);
    if (!fs.existsSync(icon) || !fs.readFileSync(icon).equals(src)) fs.writeFileSync(icon, src, { mode: 0o644 });

    const appsDir = path.join(data, 'applications');
    fs.mkdirSync(appsDir, { recursive: true });
    const old = path.join(appsDir, ID + '.desktop');   // written by v1.0
    try { if (/^Exec=.*\.AppImage/im.test(fs.readFileSync(old, 'utf8'))) fs.rmSync(old); } catch {}
    let other = false;
    for (const f of fs.readdirSync(appsDir)) {
      if (!f.endsWith('.desktop') || f === ENTRY) continue;
      const p = path.join(appsDir, f);
      let t; try { t = fs.readFileSync(p, 'utf8'); } catch { continue; }
      if (!/aeolus/i.test(f + t) || !/^Exec=.*\.AppImage/im.test(t)) continue;
      other = true;
      const n = t.replace(/^Icon=.*$/m, 'Icon=' + icon).replace(/^Name=.*$/m, 'Name=' + NAME)
        .replace(/^Comment=.*$/m, 'Comment=' + COMMENT);
      if (n !== t) fs.writeFileSync(p, n);
    }
    if (other) return;
    const entry = [
      '[Desktop Entry]', 'Type=Application', 'Name=' + NAME, 'Comment=' + COMMENT,
      'Exec=' + quoteExec(appimage) + ' %U', 'Icon=' + icon, 'Terminal=false',
      'Categories=Finance;', 'StartupWMClass=Aeolus Wallet', '',
    ].join('\n');
    const p = path.join(appsDir, ENTRY);
    let cur = ''; try { cur = fs.readFileSync(p, 'utf8'); } catch {}
    if (cur !== entry) fs.writeFileSync(p, entry, { mode: 0o644 });
  } catch (_) { }
}

module.exports = { install };
