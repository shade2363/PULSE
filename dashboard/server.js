'use strict';
// Pulse dashboard backend. No dependencies. Binds to localhost only.
const http = require('http');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { spawn, execFile } = require('child_process');

const PORT = Number(process.env.PULSE_PORT || 4777);
const ROOT = __dirname;
const PUBLIC = path.join(ROOT, 'public');
const TOKEN = crypto.randomBytes(16).toString('hex');
const SHELL_MODE = process.env.PULSE_SHELL === '1';

// ---------- catalog ----------
function readJson(p, fallback) { try { return JSON.parse(fs.readFileSync(p, 'utf8')); } catch { return fallback; } }

function steamRoots() {
  const roots = [];
  const base = 'C:\\Program Files (x86)\\Steam';
  if (!fs.existsSync(base)) return { base: null, libs: [] };
  roots.push(base);
  try {
    const vdf = fs.readFileSync(path.join(base, 'steamapps', 'libraryfolders.vdf'), 'utf8');
    for (const m of vdf.matchAll(/"path"\s+"([^"]+)"/g)) roots.push(m[1].replace(/\\\\/g, '\\'));
  } catch {}
  return { base, libs: [...new Set(roots)] };
}

// Per-game play time (minutes) and last-played time from the most recent Steam user's localconfig.vdf.
function steamPlayStats() {
  const { base } = steamRoots(); const out = {};
  if (!base) return out;
  try {
    const lu = fs.readFileSync(path.join(base, 'config', 'loginusers.vdf'), 'utf8');
    let acct = null, best = -1;
    for (const m of lu.matchAll(/"(\d{17})"\s*\{([^}]*)\}/g)) {
      const ts = Number(/"timestamp"\s+"(\d+)"/.exec(m[2])?.[1] || 0) + (/"MostRecent"\s+"1"/.test(m[2]) ? 1e12 : 0);
      if (ts > best) { best = ts; acct = String(BigInt(m[1]) - 76561197960265728n); }
    }
    if (!acct) return out;
    const txt = fs.readFileSync(path.join(base, 'userdata', acct, 'config', 'localconfig.vdf'), 'utf8');
    let cur = null;
    for (const line of txt.split(/\r?\n/)) {
      let m;
      if ((m = /^\s*"(\d+)"\s*$/.exec(line))) { cur = m[1]; continue; }
      if (!cur) continue;
      if ((m = /^\s*"LastPlayed"\s+"(\d+)"/.exec(line))) (out[cur] = out[cur] || {}).last = Number(m[1]);
      else if ((m = /^\s*"Playtime"\s+"(\d+)"/.exec(line))) (out[cur] = out[cur] || {}).mins = Number(m[1]);
    }
  } catch {}
  return out;
}

function steamGames() {
  const { base, libs } = steamRoots();
  const stats = steamPlayStats();
  const out = [];
  const skip = new Set(['228980', '1070560', '1391110', '1493710', '2180100']);
  for (const lib of libs) {
    const dir = path.join(lib, 'steamapps');
    let files = [];
    try { files = fs.readdirSync(dir).filter(f => /^appmanifest_\d+\.acf$/.test(f)); } catch { continue; }
    for (const f of files) {
      try {
        const t = fs.readFileSync(path.join(dir, f), 'utf8');
        const id = /"appid"\s+"(\d+)"/.exec(t)?.[1];
        const name = /"name"\s+"([^"]+)"/.exec(t)?.[1];
        const upd = Number(/"LastUpdated"\s+"(\d+)"/.exec(t)?.[1] || 0);
        const size = Number(/"SizeOnDisk"\s+"(\d+)"/.exec(t)?.[1] || 0);
        if (!id || !name || skip.has(id) || /^(Proton|Steam Linux Runtime|Steamworks)/i.test(name)) continue;
        const instDir = /"installdir"\s+"([^"]+)"/.exec(t)?.[1];
        const gdir = instDir ? path.join(lib, 'steamapps', 'common', instDir) : '';
        const lastMan = Number(/"LastPlayed"\s+"(\d+)"/.exec(t)?.[1] || 0);
        const st = stats[id] || {};
        const last = Math.max(lastMan, st.last || 0);
        out.push({ id: 'steam:' + id, kind: 'steam', appid: id, name, sub: 'Steam', sort: last || upd, upd, size, last, mins: st.mins || 0, dir: gdir });
      } catch {}
    }
  }
  return out;
}

function epicGames() {
  const dir = 'C:\\ProgramData\\Epic\\EpicGamesLauncher\\Data\\Manifests';
  const out = [];
  let files = [];
  try { files = fs.readdirSync(dir).filter(f => f.endsWith('.item')); } catch { return out; }
  for (const f of files) {
    const j = readJson(path.join(dir, f), null);
    if (!j || !j.DisplayName || !j.AppName) continue;
    out.push({ id: 'epic:' + j.AppName, kind: 'epic', appname: j.AppName, name: j.DisplayName, sub: 'Epic Games', sort: 0, dir: j.InstallLocation || '' });
  }
  return out;
}

const SYSTEM_APPS = [
  { id: 'sys:desktop', kind: 'desktop', name: 'Desktop', sub: 'Windows desktop', icon: 'desktop' },
  { id: 'sys:explorer', kind: 'exe', exe: 'explorer.exe', args: [], name: 'Files', sub: 'File Explorer', icon: 'folder' },
  { id: 'sys:edge', kind: 'exe', exe: 'msedge.exe', args: [], name: 'Browser', sub: 'Microsoft Edge', icon: 'globe' },
  { id: 'sys:terminal', kind: 'exe', exe: 'wt.exe', args: [], name: 'Terminal', sub: 'Windows Terminal', icon: 'terminal' },
  { id: 'sys:taskmgr', kind: 'exe', exe: 'taskmgr.exe', args: [], name: 'Task Manager', sub: 'Performance', icon: 'chart' },
];

const SETTINGS = [
  { id: 'set:wifi', kind: 'uri', uri: 'ms-settings:network-wifi', name: 'Network', sub: 'Wi-Fi & Ethernet', icon: 'wifi' },
  { id: 'set:bt', kind: 'uri', uri: 'ms-settings:bluetooth', name: 'Controllers & Bluetooth', sub: 'Devices', icon: 'gamepad' },
  { id: 'set:display', kind: 'uri', uri: 'ms-settings:display', name: 'Screen & Video', sub: 'Resolution, HDR', icon: 'display' },
  { id: 'set:sound', kind: 'uri', uri: 'ms-settings:sound', name: 'Sound', sub: 'Output & input', icon: 'sound' },
  { id: 'set:storage', kind: 'uri', uri: 'ms-settings:storagesense', name: 'Storage', sub: 'Drives & cleanup', icon: 'drive' },
  { id: 'set:update', kind: 'uri', uri: 'ms-settings:windowsupdate', name: 'System Software', sub: 'Windows Update', icon: 'update' },
  { id: 'set:all', kind: 'uri', uri: 'ms-settings:', name: 'All Settings', sub: 'Windows Settings', icon: 'gear' },
];

// Media tab: streaming/web apps opened as their own Edge app windows (over the dashboard). Extra ones: config.json "media".
const MEDIA = [
  { id: 'media:youtube', url: 'https://www.youtube.com/tv', name: 'YouTube', sub: 'Video', icon: 'play', color: '#e5262b' },
  { id: 'media:twitch', url: 'https://www.twitch.tv', name: 'Twitch', sub: 'Live streams', icon: 'tv', color: '#7b3fe4' },
  { id: 'media:netflix', url: 'https://www.netflix.com', name: 'Netflix', sub: 'Movies & shows', icon: 'tv', color: '#b0121a' },
  { id: 'media:disney', url: 'https://www.disneyplus.com', name: 'Disney+', sub: 'Movies & shows', icon: 'tv', color: '#1a3f9c' },
  { id: 'media:prime', url: 'https://www.primevideo.com', name: 'Prime Video', sub: 'Movies & shows', icon: 'tv', color: '#0f7bbf' },
  { id: 'media:spotify', url: 'https://open.spotify.com', name: 'Spotify', sub: 'Music', icon: 'music', color: '#1a9c4a' },
];
function mediaApps() {
  const cfg = readJson(path.join(ROOT, 'config.json'), {});
  const extra = (cfg.media || []).filter(a => a && a.name && /^https?:\/\//.test(a.url || '')).map((a, i) => ({ id: 'media:c' + i, url: a.url, name: a.name, sub: a.sub || 'Web', icon: a.icon || 'play', color: a.color }));
  return [...MEDIA.map(m => ({ ...m, kind: 'web' })), ...extra.map(m => ({ ...m, kind: 'web' }))];
}

function customApps() {
  const cfg = readJson(path.join(ROOT, 'config.json'), { apps: [] });
  return (cfg.apps || []).filter(a => a && a.name && a.path).map((a, i) => ({
    id: 'app:' + i, kind: 'exe', exe: a.path, args: a.args || [], name: a.name, sub: a.sub || 'App', sort: 0,
  }));
}

function discordInstall() {
  const la = process.env.LOCALAPPDATA || '';
  for (const [dir, exe, name] of [['Discord', 'Discord.exe', 'Discord'], ['DiscordPTB', 'DiscordPTB.exe', 'Discord PTB'], ['DiscordCanary', 'DiscordCanary.exe', 'Discord Canary']]) {
    const upd = path.join(la, dir, 'Update.exe');
    if (fs.existsSync(upd)) return { upd, exe, name };
  }
  return null;
}

// Tiles the user hid from the dashboard (Options > Hide this tile). Kept in hidden.json so config.json stays hand-edited only.
const HIDDEN_FILE = path.join(ROOT, 'hidden.json');
function hiddenIds() { const j = readJson(HIDDEN_FILE, []); return Array.isArray(j) ? j.filter(x => typeof x === 'string') : []; }
function setHidden(ids) { try { fs.writeFileSync(HIDDEN_FILE, JSON.stringify([...new Set(ids)], null, 2)); return true; } catch { return false; } }

// Tile order + category moves (drag a tile, or Options > Move tile). Kept in layout.json: { order: { games:[ids], media:[ids], apps:[ids] } }.
const LAYOUT_FILE = path.join(ROOT, 'layout.json');
const LAYOUT_TABS = ['games', 'media', 'apps'];
function readLayout() { const o = (readJson(LAYOUT_FILE, {}) || {}).order || {}; const r = {}; LAYOUT_TABS.forEach(k => r[k] = Array.isArray(o[k]) ? o[k].filter(x => typeof x === 'string') : []); return r; }
function applyLayout(base) {
  const byId = new Map(); LAYOUT_TABS.forEach(k => base[k].forEach(i => byId.set(i.id, i)));
  const lay = readLayout(), seen = new Set(), out = { games: [], media: [], apps: [] };
  for (const k of LAYOUT_TABS) for (const id of lay[k]) if (byId.has(id) && !seen.has(id)) { out[k].push(byId.get(id)); seen.add(id); }
  for (const k of LAYOUT_TABS) for (const i of base[k]) if (!seen.has(i.id)) { out[k].push(i); seen.add(i.id); }
  return out;
}

function catalog(all) {
  const games = [...steamGames(), ...epicGames(), ...customApps()].sort((a, b) => (b.sort || 0) - (a.sort || 0) || a.name.localeCompare(b.name));
  const d = discordInstall();
  // Discord (when installed) goes first on the home row: it launches the real client and docks it on the companion monitor.
  if (d) games.unshift({ id: 'sys:discord', kind: 'discord', name: d.name, sub: 'Chat - opens over the dashboard', icon: 'chat', color: '#5865F2', sort: 0 });
  // The Files tile opens the Pulse file manager when the File Explorer switch is on (shell menu), else Windows Explorer.
  const useFm = !!readJson(path.join(ROOT, 'shell.json'), {}).explorer;
  const apps = SYSTEM_APPS.map(a => a.id === 'sys:explorer' && useFm ? { id: 'sys:explorer', kind: 'files', name: 'Files', sub: 'Pulse Files', icon: 'folder' } : a);
  const full = { ...applyLayout({ games, media: mediaApps(), apps }), settings: SETTINGS };
  if (all) return full;
  const h = new Set(hiddenIds()); const keep = (l) => l.filter(i => !h.has(i.id));
  const hidden = [...full.games, ...full.media, ...full.apps, ...full.settings].filter(i => h.has(i.id)).map(i => ({ id: i.id, name: i.name, sub: i.sub }));
  return { games: keep(full.games), media: keep(full.media), apps: keep(full.apps), settings: keep(full.settings), hidden };
}

function findItem(id) {
  const c = catalog(true);
  return [...c.games, ...c.media, ...c.apps, ...c.settings].find(i => i.id === id);
}

// ---------- art ----------
function steamArtPath(appid) {
  const { base } = steamRoots();
  if (!base || !/^\d+$/.test(appid)) return null;
  const cache = path.join(base, 'appcache', 'librarycache');
  const names = ['library_600x900.jpg', 'library_capsule.jpg', 'header.jpg'];
  for (const n of names) {
    const p = path.join(cache, `${appid}_${n.replace('library_', 'library_').replace('.jpg', '.jpg')}`);
    if (fs.existsSync(p)) return p;
  }
  const sub = path.join(cache, appid);
  const found = (function walk(d, depth) {
    let ents = [];
    try { ents = fs.readdirSync(d, { withFileTypes: true }); } catch { return null; }
    for (const n of names) { const e = ents.find(x => x.isFile() && x.name === n); if (e) return path.join(d, n); }
    if (depth > 0) for (const e of ents) if (e.isDirectory()) { const r = walk(path.join(d, e.name), depth - 1); if (r) return r; }
    return null;
  })(sub, 2);
  return found;
}

// ---------- actions ----------
function detached(cmd, args) {
  const p = spawn(cmd, args, { detached: true, stdio: 'ignore', windowsHide: false, shell: false });
  p.on('error', () => {});
  p.unref();
}
function openUri(uri) { detached('cmd.exe', ['/c', 'start', '', uri]); }

function launch(item, body) {
  // Everything launched from the dashboard opens OVER it: drop the dashboard behind other windows (it stays running;
  // Guide button / Ctrl+Alt+Home / Ctrl+Alt+P brings it back on top).
  if (item.kind !== 'desktop' && item.kind !== 'discord') setTimeout(() => winctl(['lower']), 900);
  switch (item.kind) {
    case 'steam': return openUri('steam://rungameid/' + item.appid);
    case 'epic': return openUri(`com.epicgames.launcher://apps/${encodeURIComponent(item.appname)}?action=launch&silent=true`);
    case 'uri': return openUri(item.uri);
    case 'web': return detached('msedge.exe', ['--app=' + item.url]);
    case 'exe': return detached(item.exe, item.args || []);
    case 'desktop': return desktop();
    case 'files': return filesApp();
    case 'discord': return winctl(['discord']);
  }
}

// Desktop: in shell mode, starting explorer.exe brings up the real taskbar/desktop (it becomes the shell
// because no other explorer shell is running). In dev mode we just open a Files window.
function desktop() {
  if (SHELL_MODE) { detached('explorer.exe', []); setTimeout(() => winctl(['hide']), 700); }   // becomes the shell if none is running
  else winctl(['desktop']);                                // minimise the dashboard and show the Windows desktop (no Explorer window)
}

// Pulse Files (Finder-style file manager), its own window.
function filesApp(dir) {
  const args = ['-STA', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', path.join(ROOT, 'filemanager.ps1')];
  if (dir) args.push('-Path', dir);
  const p = spawn('powershell.exe', args, { detached: false, stdio: 'ignore', windowsHide: true, shell: false });
  p.on('error', () => {}); p.unref();
}

// PowerShell exits silently if ALL its stdio is /dev/null, so give it a log file for output.
function winctl(args) {
  let out = 'ignore';
  try { out = fs.openSync(path.join(ROOT, 'winctl.out.log'), 'a'); } catch {}
  const p = spawn('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(ROOT, 'winctl.ps1'), ...args],
    { detached: false, stdio: ['ignore', out, out], windowsHide: true, shell: false });   // hidden console, NOT detached (PowerShell needs a console)
  p.on('error', () => {}); p.unref();
}
function power(action) {
  if (action === 'sleep') return detached('rundll32.exe', ['powrprof.dll,SetSuspendState', '0,1,0']);
  if (action === 'restart') return detached('shutdown.exe', ['/r', '/t', '5']);
  if (action === 'shutdown') return detached('shutdown.exe', ['/s', '/t', '5']);
  if (action === 'signout') return detached('shutdown.exe', ['/l']);
  if (action === 'exit') {
    if (SHELL_MODE) detached('explorer.exe', []);
    detached('taskkill.exe', ['/f', '/fi', 'WINDOWTITLE eq Pulse*', '/im', 'msedge.exe']);
    setTimeout(() => process.exit(0), 400);
  }
}

// ---------- game boost ----------
function psJson(args, timeout, cb) {
  execFile('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(ROOT, 'boost.ps1'), ...args], { timeout, windowsHide: true, maxBuffer: 1 << 20 }, (err, out) => {
    if (err) return cb(null);
    try { cb(JSON.parse(out.trim())); } catch { cb(null); }
  });
}
function boostList(cb) { psJson(['list'], 20000, (j) => cb(j || { items: [], freeMB: 0, totalMB: 0, gameRunning: false })); }
// Only PIDs that the helper itself would offer can be closed, whatever the client sends.
function boostRun(pids, cb) {
  boostList((cur) => {
    const ok = new Set(cur.items.flatMap(i => [].concat(i.pids)));
    const use = [...new Set((Array.isArray(pids) ? pids : []).map(Number))].filter(p => ok.has(p));
    psJson(['run', '-Pids', use.join(',')], 60000, (j) => cb(j || { closed: 0, freedMB: 0, error: true }));
  });
}

// Per-item actions from the Options menu. Paths come from the catalog, never from the client.
function itemAction(item, act) {
  if (act === 'folder' && item.dir && fs.existsSync(item.dir)) { detached('explorer.exe', [item.dir]); return true; }
  if (act === 'store' && item.kind === 'steam') { openUri('steam://store/' + item.appid); return true; }
  if (act === 'web' && item.kind === 'web') { openUri(item.url); return true; }
  return false;
}

// ---------- control center ----------
let guideN = 0;   // bumped by the hotkey helper when the Guide button is pressed while the dashboard is in front
function netStatus(cb) {
  execFile('netsh.exe', ['wlan', 'show', 'interfaces'], { timeout: 4000, windowsHide: true }, (err, out) => {
    const ssid = !err && /^\s*SSID\s*:\s*(.+)$/m.exec(out || '')?.[1]?.trim();
    const st = !err && /^\s*State\s*:\s*(\S+)/m.exec(out || '')?.[1];
    if (ssid && /connected/i.test(st || '')) return cb('Wi-Fi: ' + ssid);
    const nics = require('os').networkInterfaces();
    const wired = Object.values(nics).flat().some(n => n && !n.internal && n.family === 'IPv4');
    cb(wired ? 'Connected (wired)' : 'Offline');
  });
}
function volume(dir) {
  const key = { up: 175, down: 174, mute: 173 }[dir]; if (!key) return;
  const n = dir === 'mute' ? 1 : 5;   // each step is 2%
  execFile('powershell.exe', ['-NoProfile', '-Command', `$w = New-Object -ComObject WScript.Shell; 1..${n} | ForEach-Object { $w.SendKeys([char]${key}) }`], { timeout: 8000, windowsHide: true }, () => {});
}

// ---------- http ----------
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json' };

function send(res, code, body, type) {
  res.writeHead(code, { 'Content-Type': type || 'application/json', 'Cache-Control': 'no-store' });
  res.end(typeof body === 'string' || Buffer.isBuffer(body) ? body : JSON.stringify(body));
}

function hostOk(req) { return req.headers.host === `127.0.0.1:${PORT}` || req.headers.host === `localhost:${PORT}`; }

const server = http.createServer((req, res) => {
  if (!hostOk(req)) return send(res, 403, { error: 'bad host' });
  const url = new URL(req.url, `http://127.0.0.1:${PORT}`);

  if (req.method === 'GET' && url.pathname === '/api/catalog') return send(res, 200, { ...catalog(), shell: SHELL_MODE, user: require('os').userInfo().username });
  if (req.method === 'GET' && url.pathname === '/api/screens') {
    return execFile('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(ROOT, 'screens.ps1')], { timeout: 8000 }, (err, out) => {
      if (err) return send(res, 200, { virtual: null, screens: [] });
      send(res, 200, out.trim());
    });
  }
  if (req.method === 'GET' && url.pathname === '/api/boost/list') return boostList((j) => send(res, 200, j));
  if (url.pathname === '/api/guide') {
    if (req.method === 'POST') guideN++;
    return send(res, 200, { n: guideN });
  }
  if (req.method === 'GET' && url.pathname === '/api/search') return send(res, 200, { results: searchAll(url.searchParams.get('q')) });
  if (req.method === 'GET' && url.pathname === '/api/mode') return send(res, 200, modeState());
  if (req.method === 'GET' && url.pathname === '/api/pad') return send(res, 200, padState);
  if (req.method === 'GET' && url.pathname === '/api/pad/stream') {
    res.writeHead(200, { 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store', Connection: 'keep-alive' });
    res.write(`data: ${JSON.stringify(padState)}\n\n`);
    padClients.add(res); req.on('close', () => padClients.delete(res));
    return;
  }
  if (req.method === 'GET' && url.pathname === '/api/status') {
    const os = require('os');
    return netStatus((network) => send(res, 200, { network, freeMB: Math.round(os.freemem() / 1048576), totalMB: Math.round(os.totalmem() / 1048576) }));
  }
  if (req.method === 'GET' && url.pathname === '/api/token') {
    return send(res, 200, { token: TOKEN });
  }
  if (req.method === 'GET' && url.pathname.startsWith('/art/steam/')) {
    const p = steamArtPath(url.pathname.split('/').pop());
    if (!p) return send(res, 404, '', 'text/plain');
    res.writeHead(200, { 'Content-Type': 'image/jpeg', 'Cache-Control': 'max-age=3600' });
    return fs.createReadStream(p).pipe(res);
  }

  if (req.method === 'POST' && url.pathname.startsWith('/api/')) {
    if (req.headers['x-pulse-token'] !== TOKEN) return send(res, 403, { error: 'bad token' });
    let data = '';
    req.on('data', c => { data += c; if (data.length > 65536) req.destroy(); });
    req.on('end', () => {
      let body = {};
      try { body = JSON.parse(data || '{}'); } catch {}
      if (url.pathname === '/api/launch') {
        const item = findItem(String(body.id));
        if (!item) return send(res, 404, { error: 'unknown item' });
        launch(item, body);
        return send(res, 200, { ok: true });
      }
      if (url.pathname === '/api/mode') {
        const m = readModes(), id = String(body.id || '');
        if (!m.modes[id]) return send(res, 404, { error: 'unknown mode' });
        m.prev = null; writeModes(m);
        return applyMode(id).then(() => send(res, 200, { ok: true }));
      }
      if (url.pathname === '/api/mode/auto') { const m = readModes(); m.auto = !!body.on; if (!m.auto) m.prev = null; writeModes(m); modeRev++; return send(res, 200, { ok: true }); }
      if (url.pathname === '/api/mode/edit') {
        const m = readModes(), id = String(body.id || ''), p = body.patch || {}; if (!m.modes[id]) return send(res, 404, { error: 'unknown mode' });
        const cur = m.modes[id], out = {};
        if ('theme' in p) out.theme = (p.theme === null || typeof p.theme === 'string') ? p.theme : cur.theme;
        if ('power' in p) out.power = (p.power === null || p.power in POWER_ALIAS) ? p.power : cur.power;
        if ('dnd' in p) out.dnd = (p.dnd === null || typeof p.dnd === 'boolean') ? p.dnd : cur.dnd;
        if ('volume' in p) out.volume = (p.volume === null || (Number.isInteger(p.volume) && p.volume >= 0 && p.volume <= 100)) ? p.volume : cur.volume;
        if ('boost' in p) out.boost = !!p.boost;
        const stored = (readJson(MODES_FILE, {}) || {}).modes || {}; m.modes[id] = { ...cur, ...out };
        // persist only what differs from the built-in defaults
        const keep = {}; for (const k of Object.keys(DEFAULT_MODES[id])) if (k !== 'name' && k !== 'desc' && JSON.stringify(m.modes[id][k]) !== JSON.stringify(DEFAULT_MODES[id][k])) keep[k] = m.modes[id][k];
        const all = {}; for (const k of Object.keys(DEFAULT_MODES)) { if (k === id) { if (Object.keys(keep).length) all[k] = keep; } else if (stored[k]) all[k] = stored[k]; }
        const store = { current: m.current, auto: m.auto, prev: m.prev, base: m.base, modes: all, perGame: m.perGame };
        try { fs.writeFileSync(MODES_FILE, JSON.stringify(store, null, 2)); } catch { return send(res, 200, { ok: false }); }
        modeRev++; return send(res, 200, { ok: true });
      }
      if (url.pathname === '/api/mode/pergame') {
        const m = readModes(), gid = String(body.gameId || ''); if (!findItem(gid)) return send(res, 404, { error: 'unknown item' });
        if (body.mode === null) delete m.perGame[gid]; else if (m.modes[String(body.mode)]) m.perGame[gid] = String(body.mode); else return send(res, 404, { error: 'unknown mode' });
        writeModes(m); modeRev++; return send(res, 200, { ok: true });
      }
      if (url.pathname === '/api/open') return send(res, 200, { ok: openFound(body) });
      if (url.pathname === '/api/layout') {
        const o = body.order || {}; const cur = catalog(true), hid = new Set(hiddenIds());
        const valid = new Set(LAYOUT_TABS.flatMap(k => cur[k].map(i => i.id))), used = new Set(), order = {};
        for (const k of LAYOUT_TABS) { order[k] = []; for (const id of (Array.isArray(o[k]) ? o[k] : [])) if (typeof id === 'string' && valid.has(id) && !used.has(id)) { order[k].push(id); used.add(id); } }
        for (const k of LAYOUT_TABS) for (const i of cur[k]) if (hid.has(i.id) && !used.has(i.id)) { order[k].push(i.id); used.add(i.id); }   // hidden tiles keep their category
        try { fs.writeFileSync(LAYOUT_FILE, JSON.stringify({ order }, null, 2)); return send(res, 200, { ok: true }); } catch { return send(res, 200, { ok: false }); }
      }
      if (url.pathname === '/api/hide') {
        if (body.all === true && body.hide === false) return send(res, 200, { ok: setHidden([]) });
        const item = findItem(String(body.id));
        if (!item) return send(res, 404, { error: 'unknown item' });
        const cur = hiddenIds().filter(x => x !== item.id);
        return send(res, 200, { ok: setHidden(body.hide === false ? cur : [...cur, item.id]) });
      }
      if (url.pathname === '/api/volume') { volume(String(body.dir)); return send(res, 200, { ok: true }); }
      if (url.pathname === '/api/boost/run') return boostRun(body.pids, (j) => send(res, 200, j));
      if (url.pathname === '/api/action') {
        const item = findItem(String(body.id));
        if (!item) return send(res, 404, { error: 'unknown item' });
        return send(res, 200, { ok: itemAction(item, String(body.act)) });
      }
      if (url.pathname === '/api/discord/close') {
            return send(res, 200, { ok: true });
      }
      if (url.pathname === '/api/power') {
        const a = String(body.action);
        if (!['sleep', 'restart', 'shutdown', 'signout', 'exit'].includes(a)) return send(res, 400, { error: 'bad action' });
        send(res, 200, { ok: true });
        return power(a);
      }
      send(res, 404, { error: 'not found' });
    });
    return;
  }

  // static
  let rel = url.pathname === '/' ? '/index.html' : decodeURIComponent(url.pathname);
  const file = path.normalize(path.join(PUBLIC, rel));
  if (!file.startsWith(PUBLIC)) return send(res, 403, 'forbidden', 'text/plain');
  fs.readFile(file, (err, buf) => {
    if (err) return send(res, 404, 'not found', 'text/plain');
    send(res, 200, buf, MIME[path.extname(file)] || 'application/octet-stream');
  });
});

// ---------- Spotlight search: tiles + every installed program (Start menu apps) + your files ----------
let startApps = [];
function loadStartApps() {
  execFile('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', 'Get-StartApps | Select-Object Name,AppID | ConvertTo-Json -Compress'],
    { timeout: 30000, windowsHide: true, maxBuffer: 8 * 1024 * 1024 }, (err, out) => {
      if (err) return;
      try { const j = JSON.parse(out); startApps = (Array.isArray(j) ? j : [j]).filter(a => a && a.Name && a.AppID).map((a, i) => ({ id: 'sa' + i, name: String(a.Name), appId: String(a.AppID) })); } catch {}
    });
}
loadStartApps(); setInterval(loadStartApps, 10 * 60 * 1000);
function searchRoots() { const h = require('os').homedir(); return ['Desktop', 'Documents', 'Downloads', 'Pictures', 'Videos', 'Music'].map(d => path.join(h, d)).filter(p => fs.existsSync(p)); }
function fileSearch(ql) {
  const out = [], t0 = Date.now(), queue = searchRoots().map(p => [p, 0]); let seen = 0;
  while (queue.length && out.length < 12 && Date.now() - t0 < 350 && seen < 8000) {
    const [dir, depth] = queue.shift(); let ents; try { ents = fs.readdirSync(dir, { withFileTypes: true }); } catch { continue; }
    for (const e of ents) {
      seen++; if (e.name.startsWith('.') || e.name === 'node_modules') continue;
      const full = path.join(dir, e.name);
      if (e.name.toLowerCase().includes(ql)) out.push({ name: e.name, path: full, dir, isDir: e.isDirectory() });
      if (e.isDirectory() && depth < 3) queue.push([full, depth + 1]);
    }
  }
  return out;
}
function scoreName(name, ql) { const n = name.toLowerCase(); if (n === ql) return 4; if (n.startsWith(ql)) return 3; if (n.split(/[\s\-_.:]+/).some(w => w.startsWith(ql))) return 2; return n.includes(ql) ? 1 : 0; }
function searchAll(q) {
  const ql = String(q || '').trim().toLowerCase().slice(0, 80); if (!ql) return [];
  const c = catalog(), res = [], names = new Set();
  for (const [k, label] of [['games', 'Games'], ['media', 'Media'], ['apps', 'Apps'], ['settings', 'Settings']]) for (const it of c[k]) { const s = scoreName(it.name, ql); if (s) { res.push({ type: 'tile', id: it.id, name: it.name, sub: label, s: s + 0.5 }); names.add(it.name.toLowerCase()); } }
  for (const a of startApps) { if (names.has(a.name.toLowerCase())) continue; const s = scoreName(a.name, ql); if (s) res.push({ type: 'app', id: a.id, name: a.name, sub: 'Program', s }); }
  res.sort((a, b) => b.s - a.s || a.name.localeCompare(b.name));
  const out = res.slice(0, 8);
  if (ql.length >= 2) for (const f of fileSearch(ql).slice(0, 5)) out.push({ type: 'file', name: f.name, sub: f.dir, path: f.path, isDir: f.isDir });
  return out;
}
function openFound(body) {
  setTimeout(() => winctl(['lower']), 900);
  if (body.type === 'app') { const a = startApps.find(x => x.id === body.id); if (!a) return false; detached('explorer.exe', ['shell:AppsFolder\\' + a.appId]); return true; }
  if (body.type === 'web') { const q = String(body.q || '').slice(0, 200); if (!q) return false; detached('msedge.exe', ['https://www.bing.com/search?q=' + encodeURIComponent(q)]); return true; }
  if (body.type === 'file') {
    const p = path.resolve(String(body.path || '')); if (!searchRoots().some(r => p === r || p.startsWith(r + path.sep)) || !fs.existsSync(p)) return false;
    if (fs.statSync(p).isDirectory() && readJson(path.join(ROOT, 'shell.json'), {}).explorer) { filesApp(p); return true; }
    detached('explorer.exe', [p]); return true;
  }
  return false;
}

// ---------- Smart modes: Home / Game / Work / Chill / Stream ----------
// A mode = theme + power plan + do-not-disturb + volume + memory trim. Switch by hand, or let Pulse do it when a game starts/stops.
// modes.json: { current, auto, prev, base, modes: {id: overrides}, perGame: {tileId: modeId} }. null = "leave that setting alone".
const MODES_FILE = path.join(ROOT, 'modes.json'), GAMEROOTS_FILE = path.join(ROOT, 'gameroots.json');
const DEFAULT_MODES = {
  home:   { name: 'Home',   desc: 'Everyday use - nothing forced',               theme: null,        power: null,          dnd: null,  volume: null, boost: false },
  game:   { name: 'Game',   desc: 'Max performance, no pop-ups, memory freed',   theme: null,        power: 'performance', dnd: true,  volume: null, boost: true },
  work:   { name: 'Work',   desc: 'Calm look, balanced power, notifications off', theme: 'mesh',      power: 'balanced',    dnd: true,  volume: 25,   boost: false },
  chill:  { name: 'Chill',  desc: 'Soft theme, quiet volume',                    theme: 'sakura',    power: 'balanced',    dnd: false, volume: 35,   boost: false },
  stream: { name: 'Stream', desc: 'Performance + no pop-ups on camera',          theme: 'synthwave', power: 'performance', dnd: true,  volume: null, boost: true },
};
const POWER_ALIAS = { balanced: 'SCHEME_BALANCED', performance: 'SCHEME_MIN', saver: 'SCHEME_MAX' };
function readModes() {
  const j = readJson(MODES_FILE, {}) || {}, modes = {};
  for (const k of Object.keys(DEFAULT_MODES)) modes[k] = { ...DEFAULT_MODES[k], ...((j.modes && j.modes[k]) || {}) };
  return { current: modes[j.current] ? j.current : 'home', auto: j.auto !== false, prev: modes[j.prev] ? j.prev : null, base: j.base || {}, modes, perGame: (j.perGame && typeof j.perGame === 'object') ? j.perGame : {} };
}
function writeModes(m) { try { fs.writeFileSync(MODES_FILE, JSON.stringify({ current: m.current, auto: m.auto, prev: m.prev, base: m.base, modes: (readJson(MODES_FILE, {}) || {}).modes || {}, perGame: m.perGame }, null, 2)); } catch {} }
function runCmd(cmd, args) { return new Promise(res => execFile(cmd, args, { windowsHide: true, timeout: 15000 }, (e, out) => res(e ? '' : String(out)))); }
const TOAST_KEY = 'HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\PushNotifications';
async function readToast() { const o = await runCmd('reg.exe', ['query', TOAST_KEY, '/v', 'ToastEnabled']); const m = o.match(/ToastEnabled\s+REG_DWORD\s+0x([0-9a-f]+)/i); return m ? parseInt(m[1], 16) : 1; }
async function setToast(v) { await runCmd('reg.exe', ['add', TOAST_KEY, '/v', 'ToastEnabled', '/t', 'REG_DWORD', '/d', String(v ? 1 : 0), '/f']); }
async function activePlan() { const o = await runCmd('powercfg.exe', ['/getactivescheme']); const m = o.match(/([0-9a-f]{8}-[0-9a-f-]{27})/i); return m ? m[1] : null; }
function modeCtl(args) { return new Promise(res => execFile('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(ROOT, 'modectl.ps1'), ...args], { windowsHide: true, timeout: 20000 }, (e, out) => res(e ? '' : String(out).trim()))); }
let modeRev = 0, activeGame = null, modeBusy = Promise.resolve();
// Settings a mode leaves as "null" go back to what you had before Pulse first changed them (base).
function applyMode(id) {
  modeBusy = modeBusy.then(async () => {
    const m = readModes(), cfg = m.modes[id]; if (!cfg) return;
    const b = m.base = m.base || {};
    if (cfg.power) { if (!b.plan) b.plan = await activePlan(); await runCmd('powercfg.exe', ['/setactive', POWER_ALIAS[cfg.power] || 'SCHEME_BALANCED']); }
    else if (b.plan) { await runCmd('powercfg.exe', ['/setactive', b.plan]); delete b.plan; }
    if (cfg.dnd !== null && cfg.dnd !== undefined) { if (b.toast === undefined) b.toast = await readToast(); await setToast(!cfg.dnd); }
    else if (b.toast !== undefined) { await setToast(b.toast); delete b.toast; }
    if (cfg.volume !== null && cfg.volume !== undefined) { if (b.volume === undefined) { const v = parseInt(await modeCtl(['getvolume']), 10); if (!isNaN(v)) b.volume = v; } await modeCtl(['volume', String(cfg.volume)]); }
    else if (b.volume !== undefined) { await modeCtl(['volume', String(b.volume)]); delete b.volume; }
    if (cfg.boost) boostRun([], () => {});
    m.current = id; writeModes(m); modeRev++;
  }).catch(() => {});
  return modeBusy;
}
function onGameChange(g) {
  activeGame = g; modeRev++;
  const m = readModes(); if (!m.auto) return;
  if (g) {
    const want = m.perGame[g.id] && m.modes[m.perGame[g.id]] ? m.perGame[g.id] : 'game';
    if (m.current !== want) { if (!m.prev) m.prev = m.current; writeModes(m); applyMode(want); }
  } else if (m.prev) { const back = m.prev; m.prev = null; writeModes(m); applyMode(back); }
}
function modeState() { const m = readModes(); return { current: m.current, auto: m.auto, modes: m.modes, perGame: m.perGame, game: activeGame, rev: modeRev }; }
function writeGameRoots() {
  try {
    const roots = catalog(true).games.filter(i => i.kind !== 'discord').map(i => i.dir ? { id: i.id, name: i.name, dir: String(i.dir).replace(/[\\/]*$/, '\\') } : (i.kind === 'exe' && i.exe ? { id: i.id, name: i.name, exe: i.exe } : null)).filter(Boolean);
    fs.writeFileSync(GAMEROOTS_FILE, JSON.stringify(roots));
  } catch {}
}
let modeProc = null;
function startModeHost() {
  if (padStopping) return;
  try { modeProc = spawn('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(ROOT, 'modehost.ps1'), '-Parent', String(process.pid), '-Roots', GAMEROOTS_FILE], { windowsHide: true, stdio: ['ignore', 'pipe', 'ignore'] }); }
  catch { return setTimeout(startModeHost, 8000); }
  let buf = '';
  modeProc.stdout.on('data', (d) => { buf += d.toString(); let nl; while ((nl = buf.indexOf('\n')) >= 0) { const line = buf.slice(0, nl).trim(); buf = buf.slice(nl + 1); if (!line) continue; try { onGameChange(JSON.parse(line).game || null); } catch {} } });
  modeProc.on('exit', () => { modeProc = null; if (!padStopping) setTimeout(startModeHost, 5000); });
}
writeGameRoots(); setInterval(writeGameRoots, 60000); setTimeout(startModeHost, 1500);
process.on('exit', () => { try { modeProc && modeProc.kill(); } catch {} });

// ---- controller bridge: padhost.ps1 reads XInput pads and streams their state; we relay it to the page (SSE) ----
let padState = { pads: [] }; const padClients = new Set(); let padProc = null, padStopping = false;
function startPadHost() {
  if (padStopping) return;
  try {
    padProc = spawn('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(ROOT, 'padhost.ps1'), '-Parent', String(process.pid)], { windowsHide: true, stdio: ['ignore', 'pipe', 'ignore'] });
  } catch { return setTimeout(startPadHost, 5000); }
  let buf = '';
  padProc.stdout.on('data', (d) => {
    buf += d.toString();
    let nl; while ((nl = buf.indexOf('\n')) >= 0) {
      const line = buf.slice(0, nl).trim(); buf = buf.slice(nl + 1);
      if (!line) continue;
      try { padState = JSON.parse(line); } catch { continue; }
      for (const c of padClients) { try { c.write(`data: ${line}\n\n`); } catch {} }
    }
  });
  padProc.on('exit', () => { padProc = null; padState = { pads: [] }; for (const c of padClients) { try { c.write('data: {"pads":[]}\n\n'); } catch {} } if (!padStopping) setTimeout(startPadHost, 3000); });
}
setInterval(() => { for (const c of padClients) { try { c.write(': ka\n\n'); } catch {} } }, 15000);
process.on('exit', () => { padStopping = true; try { padProc && padProc.kill(); } catch {} });
startPadHost();

server.listen(PORT, '127.0.0.1', () => console.log(`Pulse dashboard on http://127.0.0.1:${PORT}  shell=${SHELL_MODE}`));
