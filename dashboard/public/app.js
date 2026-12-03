'use strict';
// Pulse dashboard front-end: console-style home screen, controller + keyboard driven.

const $ = (s) => document.querySelector(s);
const ICONS = {
  desktop: '<rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8M12 16v4"/>',
  folder: '<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>',
  globe: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18"/>',
  terminal: '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M7 9l3 3-3 3M12 15h5"/>',
  chart: '<path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/>',
  wifi: '<path d="M2 9a15 15 0 0 1 20 0M5 12.5a10 10 0 0 1 14 0M8.5 16a5 5 0 0 1 7 0"/><circle cx="12" cy="19" r="1"/>',
  gamepad: '<rect x="2" y="7" width="20" height="11" rx="5"/><path d="M7 10v5M4.5 12.5h5"/><circle cx="16" cy="11.5" r=".8"/><circle cx="18.5" cy="14" r=".8"/>',
  display: '<rect x="3" y="4" width="18" height="13" rx="2"/><path d="M8 21h8"/>',
  sound: '<path d="M4 9v6h4l5 4V5L8 9z"/><path d="M16 8.5a5 5 0 0 1 0 7M18.5 6a9 9 0 0 1 0 12"/>',
  drive: '<rect x="3" y="6" width="18" height="12" rx="2"/><path d="M7 14h.01M11 14h6"/>',
  update: '<path d="M20 12a8 8 0 1 1-2.3-5.6M20 4v5h-5"/>',
  chat: '<path d="M4 5h16a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1h-8l-5 4v-4H4a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1z"/><path d="M8 10h8M8 13h5"/>',
  play: '<circle cx="12" cy="12" r="9"/><path d="M10 8.5v7l6-3.5z"/>',
  tv: '<rect x="3" y="5" width="18" height="12" rx="2"/><path d="M8 21h8M12 17v4"/>',
  music: '<path d="M9 18V6l11-2v12"/><circle cx="6.5" cy="18" r="2.5"/><circle cx="17.5" cy="16" r="2.5"/>',
  bolt: '<path d="M13 2.5L5 13.5h6l-1 8 8-11h-6z"/>',
  vdown: '<path d="M4 9v6h4l5 4V5L8 9z"/><path d="M16 10.5a3 3 0 0 1 0 3"/>',
  vup: '<path d="M4 9v6h4l5 4V5L8 9z"/><path d="M16 8.5a5 5 0 0 1 0 7M18.5 6a9 9 0 0 1 0 12"/>',
  mute: '<path d="M4 9v6h4l5 4V5L8 9z"/><path d="M16.5 9.5l5 5M21.5 9.5l-5 5"/>',
  moon: '<path d="M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z"/>',
  power: '<path d="M12 3.5v8M6.6 7a7.5 7.5 0 1 0 10.8 0"/>',
  palette: '<circle cx="12" cy="12" r="9"/><circle cx="8" cy="11" r="1.1"/><circle cx="11.5" cy="7.6" r="1.1"/><circle cx="16" cy="9.5" r="1.1"/><path d="M12 21a2.2 2.2 0 0 1 0-4.4h2.4a2.2 2.2 0 0 0 0-4.4"/>',
  gear: '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M19 5l-2 2M7 17l-2 2"/>',
};

// tabs 0..2 are shown in the bar; tab 3 (settings) is reached with the gear icon, like the PS5.
const state = {
  cc: { items: [], idx: 0 }, catalog: null, tabs: [], tab: 0, idx: {}, zone: 'row', // 'tabs' | 'row' | 'top' | 'modal'
  top: 0, modal: null, modalIdx: 0, token: null, lastBg: null, bgFlip: false,
};
const TOP = ['search', 'boost', 'gear', 'power'];
const SETTINGS_TAB = 3, LAST_TAB = 2;

// ---------- sound (synthesised, no assets) ----------
let actx = null;
function blip(freq, dur = 0.07, type = 'sine', vol = 0.05, slide = 0) {
  try {
    actx = actx || new (window.AudioContext || window.webkitAudioContext)();
    const o = actx.createOscillator(), g = actx.createGain();
    o.type = type; o.frequency.value = freq;
    if (slide) o.frequency.linearRampToValueAtTime(freq + slide, actx.currentTime + dur);
    g.gain.setValueAtTime(vol, actx.currentTime);
    g.gain.exponentialRampToValueAtTime(0.0001, actx.currentTime + dur);
    o.connect(g).connect(actx.destination); o.start(); o.stop(actx.currentTime + dur);
  } catch {}
}
const sMove = () => blip(520, 0.06, 'sine', 0.04);
const sTab = () => blip(660, 0.08, 'sine', 0.045, 80);
const sOk = () => { blip(440, 0.1, 'triangle', 0.06, 200); setTimeout(() => blip(880, 0.12, 'sine', 0.04), 70); };
const sBack = () => blip(330, 0.1, 'sine', 0.045, -90);
const sBoot = () => { [392, 523, 659, 784].forEach((f, i) => setTimeout(() => blip(f, 0.9, 'sine', 0.035), i * 180)); };

// ---------- helpers ----------
function initials(n) { return n.replace(/[^A-Za-z0-9 ]/g, '').split(/\s+/).filter(Boolean).slice(0, 2).map(w => w[0]).join('').toUpperCase() || '?'; }
function hue(n) { let h = 0; for (const c of n) h = (h * 31 + c.charCodeAt(0)) % 360; return h; }
function toast(msg) { const t = $('#toast'); t.textContent = msg; t.classList.add('show'); clearTimeout(toast.t); toast.t = setTimeout(() => t.classList.remove('show'), 2200); }
function fmtSize(b) { if (!b) return '—'; const g = b / 1073741824; return g >= 1 ? g.toFixed(1) + ' GB' : Math.round(b / 1048576) + ' MB'; }
function fmtDate(s) { return s ? new Date(s * 1000).toLocaleDateString([], { month: 'short', day: 'numeric', year: 'numeric' }) : '—'; }
const svg = (inner) => `<svg viewBox="0 0 24 24">${inner}</svg>`;

async function api(path, body, retried) {
  const r = await fetch(path, body ? { method: 'POST', headers: { 'Content-Type': 'application/json', 'x-pulse-token': state.token }, body: JSON.stringify(body) } : {});
  if (r.status === 403 && body && !retried) {   // stale token (service restarted): fetch a fresh one and retry once
    try { state.token = (await (await fetch('/api/token')).json()).token; } catch {}
    return api(path, body, true);
  }
  return r.json();
}

// ---------- build ----------
function artUrls(it) {
  if (it.kind === 'steam') return [`/art/steam/${it.appid}`, `https://cdn.cloudflare.steamstatic.com/steam/apps/${it.appid}/library_600x900.jpg`];
  return [];
}

function makeTile(it, type) {
  const el = document.createElement('div'); el.className = 'tile';
  const art = document.createElement('div'); art.className = 'art'; el.appendChild(art);
  const h = hue(it.name);
  if (type === 'games' && !it.icon) {
    art.style.setProperty('--h1', `hsl(${h} 70% 38%)`); art.style.setProperty('--h2', `hsl(${(h + 40) % 360} 70% 14%)`);
    const ph = document.createElement('div'); ph.className = 'ph'; ph.textContent = initials(it.name); art.appendChild(ph);
    const urls = artUrls(it);
    if (urls.length) {
      const img = new Image(); let i = 0;
      img.onload = () => { art.appendChild(img); ph.remove(); it._art = img.src; if (el.classList.contains('sel')) setBg(it._art); };
      img.onerror = () => { i++; if (i < urls.length) img.src = urls[i]; };
      img.src = urls[0];
    }
  } else {
    art.style.background = it.color ? `linear-gradient(145deg,${it.color},#23272f)` : `linear-gradient(145deg,hsl(${h} 65% 38%),hsl(${(h + 30) % 360} 70% 16%))`;
    const d = document.createElement('div'); d.className = 'ico'; d.innerHTML = svg(ICONS[it.icon] || ICONS.gear); art.appendChild(d);
  }
  const lb = document.createElement('div'); lb.className = 'label';
  lb.innerHTML = `<h1></h1><p></p>`; lb.querySelector('h1').textContent = it.name; lb.querySelector('p').textContent = it.sub || '';
  el.appendChild(lb);
  return el;
}

function currentList() { const t = state.tabs[state.tab]; return t ? t.items : []; }

function renderTabs() {
  const box = $('#tabs'); box.innerHTML = '';
  state.tabs.slice(0, LAST_TAB + 1).forEach((t, i) => {
    const d = document.createElement('div'); d.className = 'tab' + (i === state.tab ? ' active' : '') + (state.zone === 'tabs' && i === state.tab ? ' focus' : '');
    d.textContent = t.name; box.appendChild(d);
  });
  [['search', '#searchbtn'], ['boost', '#boostbtn'], ['gear', '#gearbtn'], ['power', '#powerbtn']].forEach(([k, sel]) => $(sel).classList.toggle('focus', state.zone === 'top' && TOP[state.top] === k));
}

function renderRow() {
  const t = state.tabs[state.tab]; const row = $('#row'); row.innerHTML = '';
  t.items.forEach(it => row.appendChild(makeTile(it, t.key)));
  if (!t.items.length) { row.innerHTML = `<div class="label" style="opacity:1;position:static"><h1>${t.key === 'games' ? 'No games found' : 'Nothing here'}</h1><p>${t.key === 'games' ? 'Install a game in Steam or Epic, or add apps in config.json' : ''}</p></div>`; }
  updateSelection(true);
}

function setBg(url) {
  document.body.classList.toggle('hasart', !!url);
  if (url === state.lastBg) return; state.lastBg = url;
  const a = $('#bgA'), b = $('#bgB'); const on = state.bgFlip ? b : a, off = state.bgFlip ? a : b; state.bgFlip = !state.bgFlip;
  if (url) { on.style.backgroundImage = `url("${url}")`; on.classList.add('on'); } else on.classList.remove('on');
  off.classList.remove('on');
}

function ago(sec) {
  if (!sec) return 'Never';
  const d = Math.floor((Date.now() / 1000 - sec) / 86400);
  if (d <= 0) return 'Today'; if (d === 1) return 'Yesterday'; if (d < 30) return d + ' days ago';
  if (d < 365) return Math.round(d / 30) + ' mo ago'; return Math.round(d / 365) + ' yr ago';
}
function fmtHours(m) { if (!m) return '—'; return m < 60 ? m + ' min' : (m / 60).toFixed(m < 600 ? 1 : 0) + ' hrs'; }
function renderCards(it, key) {
  const box = $('#cards');
  if (key !== 'games' || !it || it.kind === 'discord') { box.innerHTML = ''; return; }
  const c = (k, v, s, cls) => `<div class="card ${cls || ''}"><small>${k}</small><b>${v}</b>${s ? `<em>${s}</em>` : ''}</div>`;
  if (it.kind === 'steam') {
    box.innerHTML = c('Last played', ago(it.last), it.last ? fmtDate(it.last) : 'Not played yet', 'hot')
      + c('Time played', fmtHours(it.mins), it.mins ? 'Total on Steam' : 'No play time recorded')
      + c('Installed size', fmtSize(it.size), it.sub || '')
      + c('Last updated', fmtDate(it.upd), ago(it.upd));
  } else {
    box.innerHTML = c('Library', it.sub || '—', 'Installed');
  }
}

function updateSelection(instant) {
  const list = currentList(); const t = state.tabs[state.tab]; const i = Math.min(state.idx[t.key] || 0, Math.max(0, list.length - 1));
  const tiles = [...$('#row').querySelectorAll('.tile')];
  tiles.forEach((el, n) => el.classList.toggle('sel', n === i && (state.zone === 'row' || state.zone === 'modal' || state.zone === 'cc')));
  if (!list.length) { setBg(null); renderCards(null, t.key); renderCompanion(null, t.key); return; }
  const it = list[i];
  $('#ctatext').textContent = it.kind === 'desktop' ? 'Open Desktop' : it.kind === 'discord' ? 'Open Discord' : t.key === 'settings' || t.key === 'media' ? 'Open' : t.key === 'games' ? 'Play' : 'Launch';
  $('#actions').style.visibility = state.zone === 'row' || state.zone === 'modal' || state.zone === 'cc' ? 'visible' : 'hidden';
  renderCards(it, t.key); renderCompanion(it, t.key);
  setBg(t.key === 'games' ? (it._art || null) : null);
  const small = L.U * 15.5, gap = L.U * 2.2;
  const row = $('#row'); if (instant) row.style.transition = 'none';
  row.style.transform = `translateX(${-Math.round(i * (small + gap))}px)`;
  if (instant) { void row.offsetWidth; row.style.transition = ''; }
}

// ---------- actions ----------
async function activate() {
  const t = state.tabs[state.tab]; const it = currentList()[state.idx[t.key] || 0]; if (!it) return;
  sOk();
  if (it.kind === 'ui') { it.run(); return; }
  const el = $('#row').querySelectorAll('.tile')[state.idx[t.key] || 0]; if (el) { el.classList.remove('pulse'); void el.offsetWidth; el.classList.add('pulse'); }
  toast(it.kind === 'desktop' ? 'Opening desktop…' : `Starting ${it.name}…`);
  try { await api('/api/launch', { id: it.id }); } catch { toast('Could not reach dashboard service'); }
}

// ---------- Control Center (Guide / PS button, C or F4, or click the avatar) ----------
function toggleCC() { if (state.zone === 'cc') closeCC(); else if (state.zone !== 'modal' && state.zone !== 'spot') openCC(); }
function vol(dir, label) { api('/api/volume', { dir }).catch(() => {}); toast(label); }
async function openCC() {
  const leave = (fn) => () => { closeCC(); fn(); };
  state.cc.items = [
    { label: 'Modes', icon: 'bolt', run: leave(openModes) },
    { label: 'Game Boost', icon: 'bolt', run: leave(openBoost) },
    { label: 'Volume down', icon: 'vdown', run: () => vol('down', 'Volume down') },
    { label: 'Mute', icon: 'mute', run: () => vol('mute', 'Mute toggled') },
    { label: 'Volume up', icon: 'vup', run: () => vol('up', 'Volume up') },
    { label: 'Desktop', icon: 'desktop', run: leave(() => api('/api/launch', { id: 'sys:desktop' })) },
    { label: 'Sound', icon: 'sound', run: leave(() => api('/api/launch', { id: 'set:sound' })) },
    { label: 'Settings', icon: 'gear', run: leave(() => { state.zone = 'row'; gotoTab(SETTINGS_TAB); }) },
    { label: 'Sleep', icon: 'moon', run: leave(() => api('/api/power', { action: 'sleep' })) },
    { label: 'Power', icon: 'power', run: leave(openPower) },
  ];
  state.cc.idx = 0; state.zone = 'cc'; renderCC(); renderTabs(); updateSelection();
  $('#cc').classList.remove('hidden'); sOk();
  const pads = activePads();
  const pad = pads.length ? padName(pads[0]) : 'No controller';
  $('#ccstat').innerHTML = '';
  let st = null; try { st = await api('/api/status'); } catch {}
  const card = (k, v) => `<div class="card"><small>${esc(k)}</small><b>${esc(v)}</b></div>`;
  $('#ccstat').innerHTML = card('Network', st ? st.network : '—')
    + card('Controller', pad)
    + card('Memory free', st ? `${(st.freeMB / 1024).toFixed(1)} of ${Math.round(st.totalMB / 1024)} GB` : '—')
    + card('Time', new Date().toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }));
}
function renderCC() {
  const box = $('#ccrow'); box.innerHTML = '';
  state.cc.items.forEach((it, i) => {
    const d = document.createElement('div'); d.className = 'ccb' + (i === state.cc.idx ? ' sel' : '');
    d.innerHTML = `<div class="cico">${svg(ICONS[it.icon])}</div><span>${esc(it.label)}</span>`; box.appendChild(d);
  });
}
function closeCC() { if (state.zone !== 'cc') return; state.zone = 'row'; $('#cc').classList.add('hidden'); renderTabs(); updateSelection(); }

// ---------- options menu (the ... button) ----------
function showMenu(title, items, opts) {
  state.zone = 'modal'; state.modal = items; state.modalIdx = 0; state.modalCancel = (opts && opts.onCancel) || null;
  $('#modal').classList.toggle('peek', !!(opts && opts.peek));
  $('#mtitle').textContent = title; renderModal(); $('#modal').classList.remove('hidden'); sOk();
}
function openOptions() {
  const t = state.tabs[state.tab]; const it = currentList()[state.idx[t.key] || 0]; if (!it) return;
  if (it.kind === 'ui') { showMenu(it.name, [{ label: 'Open', run: () => it.run() }, { label: 'Cancel', run: () => {} }]); return; }
  const act = (a) => () => api('/api/action', { id: it.id, act: a }).then(r => { if (!r.ok) toast('Not available for this item'); }).catch(() => toast('Could not reach dashboard service'));
  const items = [{ label: it.kind === 'desktop' ? 'Open Desktop' : t.key === 'games' ? 'Play' : 'Open', run: () => activate() }];
  if (it.dir) items.push({ label: 'Open install folder', sub: it.dir, run: act('folder') });
  if (it.kind === 'steam') items.push({ label: 'View store page', sub: 'Opens in Steam', run: act('store') });
  if (it.kind === 'web') items.push({ label: 'Open in browser', sub: it.url, run: act('web') });
  if (it.kind !== 'ui') items.push({ label: 'Game Boost', sub: 'Free up memory before you play', run: () => setTimeout(openBoost, 0) });
  if (TABKEYS.includes(t.key) && it.kind !== 'ui') items.push({ label: 'Move tile', sub: 'Reorder it or send it to another category', run: () => setTimeout(openMove, 0) });
  if (t.key === 'games') items.push({ label: 'Game mode...', sub: 'Mode used when this game starts: ' + modeName(state.mode && state.mode.perGame[it.id]), run: () => setTimeout(() => openGameMode(it), 0) });
  if (it.kind !== 'ui') items.push({ label: 'Hide this tile', sub: 'Remove it from the dashboard (bring it back from Options)', run: () => hideTile(it, true) });
  const nh = (state.catalog.hidden || []).length;
  if (nh) items.push({ label: `Hidden tiles (${nh})`, sub: 'Show a hidden tile again', run: () => setTimeout(openHidden, 0) });
  items.push({ label: 'Cancel', run: () => {} });
  showMenu(it.name, items);
}

// ---------- themes (Settings > Themes) ----------
function settingsItems() {
  const t = PULSE_THEME.list.find(x => x.id === PULSE_THEME.current());
  const md = state.mode && state.mode.modes[state.mode.current];
  return [{ id: 'ui:themes', kind: 'ui', name: 'Themes', sub: 'Now: ' + (t ? t.name : ''), icon: 'palette', color: '#7b3fe4', run: () => setTimeout(openThemes, 0) },
    { id: 'ui:modes', kind: 'ui', name: 'Modes', sub: 'Now: ' + (md ? md.name : 'Home'), icon: 'bolt', color: '#e4803f', run: () => setTimeout(openModes, 0) }, ...state.catalog.settings];
}
function refreshThemeTile() {
  const st = state.tabs.find(t => t.key === 'settings'); const t = PULSE_THEME.list.find(x => x.id === PULSE_THEME.current());
  if (st && st.items[0] && st.items[0].id === 'ui:themes') { st.items[0].sub = 'Now: ' + (t ? t.name : ''); if (state.tabs[state.tab] === st) renderRow(); }
}
function openThemes() {
  const cur = PULSE_THEME.current();
  const items = PULSE_THEME.list.map(t => ({ label: t.name + (t.id === cur ? '   (current)' : ''), sub: t.desc, swatch: t.swatch, preview: () => PULSE_THEME.set(t.id, false), run: () => { PULSE_THEME.set(t.id, true); refreshThemeTile(); toast(`Theme: ${t.name}`); } }));
  items.push({ label: 'Cancel', run: () => {}, preview: () => PULSE_THEME.set(cur, false) });
  showMenu('Themes', items, { peek: true, onCancel: () => PULSE_THEME.set(cur, false) });
  state.modalIdx = Math.max(0, PULSE_THEME.list.findIndex(t => t.id === cur)); renderModal();
}

// ---------- Smart modes ----------
state.mode = null;
const modeName = (id) => (id && state.mode && state.mode.modes[id]) ? state.mode.modes[id].name : 'Automatic (Game)';
const POWERS = [null, 'balanced', 'performance', 'saver'], POWER_LBL = { balanced: 'Balanced', performance: 'High performance', saver: 'Power saver' };
const VOLS = [null, 10, 25, 35, 50, 75, 100];
function baseTheme() { try { return localStorage.getItem('pulse.theme'); } catch { return null; } }
let lastLook = '#';
function applyModeLook(first) {
  const m = state.mode; if (!m) return; const cfg = m.modes[m.current]; if (!cfg) return;
  const key = m.current + '|' + (cfg.theme || ''); if (key === lastLook) return; lastLook = key;
  const want = cfg.theme || baseTheme() || PULSE_THEME.current();
  if (PULSE_THEME.list.some(t => t.id === want) && PULSE_THEME.current() !== want && state.zone !== 'modal') PULSE_THEME.set(want, false);
  refreshThemeTile();
}
function updateModeChip() {
  const m = state.mode; let c = $('#modechip');
  if (!c) { c = document.createElement('span'); c.id = 'modechip'; $('#status').insertBefore(c, $('#pad')); }
  const cfg = m && m.modes[m.current], show = cfg && m.current !== 'home';
  c.classList.toggle('on', !!show); c.textContent = show ? cfg.name + ' mode' : '';
  c.title = m && m.game ? 'Playing ' + m.game.name : '';
  const st = state.tabs.find(t => t.key === 'settings'); const mt = st && st.items.find(i => i.id === 'ui:modes');
  if (mt) { mt.sub = 'Now: ' + (cfg ? cfg.name : 'Home'); if (state.tabs[state.tab] === st) renderRow(); }
}
let modeRevSeen = -1;
async function pollMode() {
  try {
    const m = await api('/api/mode'); const prev = state.mode; state.mode = m;
    if (m.rev !== modeRevSeen) {
      modeRevSeen = m.rev; applyModeLook();
      if (prev && prev.current !== m.current) toast(`${m.modes[m.current].name} mode` + (m.game ? ` - ${m.game.name}` : ''));
      updateModeChip();
    }
  } catch {}
}
async function setMode(id) {
  if (state.mode) { state.mode.current = id; applyModeLook(); updateModeChip(); }
  try { await api('/api/mode', { id }); toast(`${modeName(id)} mode`); } catch { toast('Could not switch mode'); }
  pollMode();
}
function openModes() {
  const m = state.mode; if (!m) { toast('Modes not ready yet'); return; }
  const items = Object.keys(m.modes).map(id => ({ label: m.modes[id].name + (id === m.current ? '   (current)' : ''), sub: m.modes[id].desc, run: () => setMode(id) }));
  const auto = { label: 'Auto-switch for games', sub: 'Switch mode when a game starts, switch back when it closes', checked: m.auto, keep: true };
  auto.run = () => { auto.checked = !auto.checked; m.auto = auto.checked; api('/api/mode/auto', { on: auto.checked }).catch(() => {}); };
  items.push(auto, { label: 'Edit modes...', sub: 'Choose what each mode changes', run: () => setTimeout(openModeEditPick, 0) }, { label: 'Cancel', run: () => {} });
  showMenu('Modes', items);
  state.modalIdx = Math.max(0, Object.keys(m.modes).indexOf(m.current)); renderModal();
}
function openModeEditPick() {
  const m = state.mode; const items = Object.keys(m.modes).map(id => ({ label: m.modes[id].name, sub: m.modes[id].desc, run: () => setTimeout(() => openModeEditor(id), 0) }));
  items.push({ label: 'Back', run: () => setTimeout(openModes, 0) }); showMenu('Edit which mode?', items);
}
function openModeEditor(id) {
  const m = state.mode, cfg = m.modes[id];
  const save = (patch) => { Object.assign(cfg, patch); api('/api/mode/edit', { id, patch }).catch(() => toast('Could not save')); };
  const cyc = (arr, v) => arr[(Math.max(0, arr.findIndex(x => x === v)) + 1) % arr.length];
  const themeIds = [null, ...PULSE_THEME.list.map(t => t.id)];
  const rows = [
    { f: 'theme', name: 'Theme', show: () => cfg.theme ? (PULSE_THEME.list.find(t => t.id === cfg.theme) || {}).name : 'Keep my theme', next: () => cyc(themeIds, cfg.theme) },
    { f: 'power', name: 'Power plan', show: () => cfg.power ? POWER_LBL[cfg.power] : 'Leave as is', next: () => cyc(POWERS, cfg.power) },
    { f: 'dnd', name: 'Notifications', show: () => cfg.dnd === true ? 'Off (do not disturb)' : cfg.dnd === false ? 'On' : 'Leave as is', next: () => cyc([null, true, false], cfg.dnd) },
    { f: 'volume', name: 'Volume', show: () => cfg.volume === null ? 'Leave as is' : cfg.volume + '%', next: () => cyc(VOLS, cfg.volume) },
    { f: 'boost', name: 'Free up memory', show: () => cfg.boost ? 'Yes (never closes apps)' : 'No', next: () => !cfg.boost },
  ];
  const items = rows.map(r => { const it = { keep: true, label: `${r.name}: ${r.show()}`, run: () => { save({ [r.f]: r.next() }); it.label = `${r.name}: ${r.show()}`; if (r.f === 'theme' && m.current === id) { lastLook = '#'; applyModeLook(); } } }; return it; });
  items.push({ label: 'Back', run: () => setTimeout(openModeEditPick, 0) });
  showMenu(`Edit ${cfg.name} mode`, items);
}
function openGameMode(it) {
  const m = state.mode; if (!m) return; const cur = m.perGame[it.id] || null;
  const pick = (mode) => () => { api('/api/mode/pergame', { gameId: it.id, mode }).then(() => { m.perGame = { ...m.perGame }; if (mode) m.perGame[it.id] = mode; else delete m.perGame[it.id]; toast(`${it.name}: ${modeName(mode)}`); }).catch(() => toast('Could not save')); };
  const items = [{ label: 'Automatic (Game mode)' + (!cur ? '   (current)' : ''), run: pick(null) }, ...Object.keys(m.modes).map(id => ({ label: m.modes[id].name + (cur === id ? '   (current)' : ''), sub: m.modes[id].desc, run: pick(id) })), { label: 'Cancel', run: () => {} }];
  showMenu(`${it.name} - mode when it starts`, items);
}

// ---------- move / reorder tiles ----------
const TABKEYS = ['games', 'media', 'apps'];
function saveLayout() {
  const order = {}; TABKEYS.forEach(k => { order[k] = state.tabs.find(t => t.key === k).items.map(i => i.id); });
  return api('/api/layout', { order }).then(r => { if (!r.ok) toast('Could not save the layout'); }).catch(() => toast('Could not save the layout'));
}
function moveWithin(from, to) {
  const t = state.tabs[state.tab]; if (to < 0 || to >= t.items.length || from === to) return;
  const [it] = t.items.splice(from, 1); t.items.splice(to, 0, it); state.idx[t.key] = to; renderRow(); saveLayout();
}
function moveToTab(it, key) {
  const from = state.tabs[state.tab], to = state.tabs.find(t => t.key === key), i = from.items.indexOf(it); if (i < 0 || !to) return;
  from.items.splice(i, 1); to.items.push(it); state.idx[from.key] = Math.min(state.idx[from.key] || 0, Math.max(0, from.items.length - 1));
  renderRow(); saveLayout(); toast(`Moved ${it.name} to ${to.name}`);
}
function openMove() {
  const t = state.tabs[state.tab], i = state.idx[t.key] || 0, it = t.items[i]; if (!it) return; const last = t.items.length - 1;
  const items = [];
  if (i > 0) items.push({ label: 'Move left', run: () => moveWithin(i, i - 1) });
  if (i < last) items.push({ label: 'Move right', run: () => moveWithin(i, i + 1) });
  if (i > 0) items.push({ label: 'Move to start', run: () => moveWithin(i, 0) });
  if (i < last) items.push({ label: 'Move to end', run: () => moveWithin(i, last) });
  state.tabs.filter(x => TABKEYS.includes(x.key) && x.key !== t.key).forEach(x => items.push({ label: `Move to ${x.name}`, run: () => moveToTab(it, x.key) }));
  items.push({ label: 'Cancel', run: () => {} }); showMenu(`Move ${it.name}`, items);
}

// ---------- Spotlight search (search button, / or Ctrl+K) ----------
const OSK = ['1234567890', 'QWERTYUIOP', 'ASDFGHJKL', 'ZXCVBNM'];
const OSK_LAST = ['SPACE', 'DEL', 'CLEAR'];
const padActive = () => state.xpads.length > 0 || browserPads().length > 0;
const spotCmds = [
  ['Game Boost', 'Free up memory', () => openBoost()], ['Themes', 'Change the look', () => { state.zone = 'row'; gotoTab(SETTINGS_TAB); setTimeout(openThemes, 0); }],
  ['Settings', 'Dashboard settings', () => { state.zone = 'row'; gotoTab(SETTINGS_TAB); }], ['Control Center', 'Volume, network, quick actions', () => openCC()],
  ['Desktop', 'Go to the Windows desktop', () => api('/api/launch', { id: 'sys:desktop' })], ['Sleep', 'Put the PC to sleep', () => api('/api/power', { action: 'sleep' })],
  ['Restart', 'Restart in 5 seconds', () => api('/api/power', { action: 'restart' })], ['Shut Down', 'Shut down in 5 seconds', () => api('/api/power', { action: 'shutdown' })],
  ['Power menu', 'Sleep, restart, shut down', () => openPower()], ['Modes', 'Game, Work, Chill, Stream...', () => openModes()],
];
function modeCmds() { const m = state.mode; return m ? Object.keys(m.modes).map(id => [m.modes[id].name + ' mode', m.modes[id].desc, () => setMode(id)]) : []; }
function tryCalc(q) {
  if (!/^[0-9+\-*/().,\s^]+$/.test(q) || !/\d/.test(q) || !/[+\-*/^]/.test(q.replace(/^\s*-/, ''))) return null;
  try { const v = Function('"use strict";return (' + q.replace(/\^/g, '**').replace(/,/g, '.') + ')')(); return typeof v === 'number' && isFinite(v) ? String(Math.round(v * 1e10) / 1e10) : null; } catch { return null; }
}
function openSpot() {
  if (state.zone === 'modal' || state.zone === 'cc') return;
  state.spot = { q: '', res: [], idx: 0, area: padActive() ? 'osk' : 'res', ky: 1, kx: 0 };
  state.zone = 'spot'; $('#spot').classList.remove('hidden'); renderSpot(); sOk();
}
function closeSpot() { if (state.zone !== 'spot') return; state.zone = 'row'; $('#spot').classList.add('hidden'); updateSelection(); renderTabs(); }
let spotTimer = 0, spotSeq = 0;
function spotQuery() {
  clearTimeout(spotTimer);
  spotTimer = setTimeout(async () => {
    const q = state.spot.q.trim(), seq = ++spotSeq; let rows = [];
    if (q) {
      const calc = tryCalc(q); if (calc !== null) rows.push({ type: 'calc', name: calc, sub: `${q}  -  Enter copies the answer` });
      const ql = q.toLowerCase(); for (const [n, sub, run] of [...spotCmds, ...modeCmds()]) if (n.toLowerCase().startsWith(ql) || (ql.length > 2 && n.toLowerCase().includes(ql))) rows.push({ type: 'cmd', name: n, sub, run });
      try { rows.push(...(await (await fetch('/api/search?q=' + encodeURIComponent(q))).json()).results); } catch {}
      rows.push({ type: 'web', name: `Search the web for "${q}"`, sub: 'Opens your browser' });
    }
    if (seq !== spotSeq || state.zone !== 'spot') return;
    state.spot.res = rows; state.spot.idx = 0; renderSpot();
  }, 110);
}
function renderSpot() {
  const sp = state.spot; $('#spotin').textContent = sp.q; $('#spotq').classList.toggle('has', !!sp.q);
  const tag = { tile: 'Tile', app: 'Program', file: 'File', cmd: 'Command', calc: 'Calculator', web: 'Web' };
  $('#spotres').innerHTML = sp.res.map((r, i) => `<div class="sr${sp.area === 'res' && i === sp.idx ? ' sel' : ''}" data-i="${i}"><div class="bd" style="--h:${hue(r.name)}">${r.type === 'calc' ? '=' : r.type === 'web' ? '?' : r.type === 'file' ? (r.isDir ? 'D' : 'F') : esc(initials(r.name))}</div><div class="tx"><div class="nm">${esc(r.name)}</div><small>${esc(r.sub || '')}</small></div><span class="tg">${tag[r.type] || ''}</span></div>`).join('');
  const sel = $('#spotres .sel'); if (sel && sel.scrollIntoView) sel.scrollIntoView({ block: 'nearest' });
  const osk = $('#osk'); osk.classList.toggle('on', padActive() || sp.oskOn);
  osk.innerHTML = [...OSK, OSK_LAST].map((row, y) => `<div class="kr">${(typeof row === 'string' ? [...row] : row).map((k, x) => `<div class="k${typeof row === 'string' ? '' : ' w'}${sp.area === 'osk' && sp.ky === y && sp.kx === x ? ' sel' : ''}" data-y="${y}" data-x="${x}">${k === 'DEL' ? '&#9003;' : k === 'SPACE' ? 'space' : k === 'CLEAR' ? 'clear' : k}</div>`).join('')}</div>`).join('');
}
function spotType(ch) { state.spot.q += ch; spotQuery(); renderSpot(); }
function spotBackspace() { state.spot.q = state.spot.q.slice(0, -1); spotQuery(); renderSpot(); }
function spotNav(dir) {
  const sp = state.spot; sMove();
  if (sp.area === 'res') {
    if (dir === 'up') sp.idx = Math.max(0, sp.idx - 1);
    else if (dir === 'down') { if (sp.idx < sp.res.length - 1) sp.idx++; else if (padActive() || sp.oskOn) { sp.area = 'osk'; sp.ky = 0; sp.kx = Math.min(sp.kx, OSK[0].length - 1); } }
  } else {
    const rows = [...OSK, OSK_LAST]; const len = (y) => rows[y].length;
    if (dir === 'left') sp.kx = Math.max(0, sp.kx - 1); else if (dir === 'right') sp.kx = Math.min(len(sp.ky) - 1, sp.kx + 1);
    else if (dir === 'down') { sp.ky = Math.min(rows.length - 1, sp.ky + 1); sp.kx = Math.min(sp.kx, len(sp.ky) - 1); }
    else if (dir === 'up') { if (sp.ky > 0) { sp.ky--; sp.kx = Math.min(sp.kx, len(sp.ky) - 1); } else if (sp.res.length) { sp.area = 'res'; sp.idx = sp.res.length - 1; } }
  }
  renderSpot();
}
function spotAccept() {
  const sp = state.spot;
  if (sp.area === 'res') { const r = sp.res[sp.idx]; if (r) spotRun(r); return; }
  const row = [...OSK, OSK_LAST][sp.ky]; const k = typeof row === 'string' ? row[sp.kx] : row[sp.kx]; sOk();
  if (k === 'SPACE') spotType(' '); else if (k === 'DEL') spotBackspace(); else if (k === 'CLEAR') { sp.q = ''; spotQuery(); renderSpot(); } else spotType(k.toLowerCase());
}
async function spotRun(r) {
  const q = state.spot.q.trim(); closeSpot(); sOk();
  try {
    if (r.type === 'tile') { toast(`Starting ${r.name}...`); await api('/api/launch', { id: r.id }); }
    else if (r.type === 'app' || r.type === 'file') { toast(`Opening ${r.name}...`); await api('/api/open', { type: r.type, id: r.id, path: r.path }); }
    else if (r.type === 'web') { toast('Opening your browser...'); await api('/api/open', { type: 'web', q }); }
    else if (r.type === 'calc') { try { await navigator.clipboard.writeText(r.name); toast('Copied ' + r.name); } catch { toast('= ' + r.name); } }
    else if (r.type === 'cmd') r.run();
  } catch { toast('Could not reach dashboard service'); }
}
function spotKey(e) {
  const k = e.key;
  if (k === 'Escape') closeSpot();
  else if (k === 'Enter') { if (state.spot.area === 'res') { const r = state.spot.res[state.spot.idx]; if (r) spotRun(r); } else spotAccept(); }
  else if (k === 'ArrowUp' || k === 'ArrowDown' || k === 'ArrowLeft' || k === 'ArrowRight') { if (state.spot.area === 'res' && (k === 'ArrowLeft' || k === 'ArrowRight')) return e.preventDefault(); spotNav(k.slice(5).toLowerCase()); }
  else if (k === 'Backspace') spotBackspace();
  else if (k.length === 1 && !e.ctrlKey && !e.metaKey && !e.altKey) { state.spot.area = 'res'; spotType(k); }
  else if (k === 'Tab') { state.spot.oskOn = !state.spot.oskOn; renderSpot(); }
  else return;
  e.preventDefault();
}
$('#spotres').addEventListener('click', (e) => { const el = e.target.closest('.sr'); if (el && state.zone === 'spot') spotRun(state.spot.res[+el.dataset.i]); });
$('#spotres').addEventListener('mousemove', (e) => { const el = e.target.closest('.sr'); if (el && state.zone === 'spot' && (+el.dataset.i !== state.spot.idx || state.spot.area !== 'res')) { state.spot.idx = +el.dataset.i; state.spot.area = 'res'; renderSpot(); } });
$('#osk').addEventListener('click', (e) => { const el = e.target.closest('.k'); if (!el) return; Object.assign(state.spot, { area: 'osk', ky: +el.dataset.y, kx: +el.dataset.x }); spotAccept(); });
$('#spot').addEventListener('click', (e) => { if (e.target.id === 'spot') { sBack(); closeSpot(); } });

// ---------- hide / show tiles ----------
async function reloadCatalog() {
  state.catalog = await api('/api/catalog');
  const src = { games: state.catalog.games, media: state.catalog.media, apps: state.catalog.apps, settings: settingsItems() };
  state.tabs.forEach(t => { t.items = src[t.key]; state.idx[t.key] = Math.min(state.idx[t.key] || 0, Math.max(0, t.items.length - 1)); });
  renderTabs(); renderRow();
}
async function hideTile(it, hide) {
  try { const r = await api('/api/hide', { id: it.id, hide }); if (!r.ok) return toast('Could not save that change'); await reloadCatalog(); toast(hide ? `Hid ${it.name}` : `${it.name} is back`); }
  catch { toast('Could not reach dashboard service'); }
}
function openHidden() {
  const hs = state.catalog.hidden || [];
  const items = hs.map(h => ({ label: h.name, sub: 'Show again', run: () => hideTile(h, false) }));
  if (hs.length > 1) items.push({ label: 'Show all', run: async () => { try { await api('/api/hide', { all: true, hide: false }); await reloadCatalog(); toast('All tiles are back'); } catch { toast('Could not reach dashboard service'); } } });
  items.push({ label: 'Back', run: () => {} });
  showMenu('Hidden tiles', items);
}

// ---------- Game Boost: free RAM + close background apps (you confirm the list first) ----------
async function openBoost() {
  state.zone = 'modal'; $('#mtitle').textContent = 'Game Boost'; state.modal = [{ label: 'Scanning…', run: () => {} }]; state.modalIdx = 0; renderModal(); $('#modal').classList.remove('hidden'); sOk();
  let info; try { info = await api('/api/boost/list'); } catch { info = null; }
  if (!info) { state.modal = [{ label: 'Could not scan', sub: 'Dashboard service did not respond', run: () => {} }, { label: 'Cancel', run: () => {} }]; renderModal(); return; }
  const rows = info.items.map(i => ({ label: `${i.name}  -  ${i.mb >= 1024 ? (i.mb / 1024).toFixed(1) + ' GB' : i.mb + ' MB'}`, sub: i.suggested ? 'Background app' : 'Large app (not ticked)', checked: i.suggested, pids: i.pids, keep: true }));
  rows.forEach(r => { r.run = () => { r.checked = !r.checked; }; });
  const free = (info.freeMB / 1024).toFixed(1), tot = (info.totalMB / 1024).toFixed(0);
  const go = {
    label: 'Boost now', sub: `${free} of ${tot} GB free. Ticked apps close (save your work first); then memory is trimmed.` + (info.gameRunning ? ' A running game is left alone.' : ''),
    run: async () => {
      const pids = rows.filter(r => r.checked).flatMap(r => r.pids);
      toast('Boosting…');
      try {
        const r = await api('/api/boost/run', { pids });
        toast(r.error ? 'Boost did not finish' : `Freed ${r.freedMB >= 1024 ? (r.freedMB / 1024).toFixed(1) + ' GB' : r.freedMB + ' MB'}${r.closed ? `, closed ${r.closed} app${r.closed > 1 ? 's' : ''}` : ''}`);
      } catch { toast('Could not reach dashboard service'); }
    },
  };
  state.modal = [...rows, go, { label: 'Cancel', run: () => {} }]; state.modalIdx = rows.length; renderModal();
}

function openPower() {
  state.zone = 'modal'; state.modal = [
    { label: 'Open Desktop', sub: 'Normal Windows desktop', run: () => api('/api/launch', { id: 'sys:desktop' }) },
    { label: 'Sleep', run: () => api('/api/power', { action: 'sleep' }) },
    { label: 'Restart', sub: 'Restarts in 5 seconds', run: () => api('/api/power', { action: 'restart' }) },
    { label: 'Shut Down', sub: 'Shuts down in 5 seconds', run: () => api('/api/power', { action: 'shutdown' }) },
    { label: 'Sign Out', run: () => api('/api/power', { action: 'signout' }) },
    { label: 'Close Dashboard', sub: 'Exit to Windows', run: () => api('/api/power', { action: 'exit' }) },
    { label: 'Cancel', run: () => {} },
  ];
  state.modalIdx = 0; $('#mtitle').textContent = 'Power'; renderModal(); $('#modal').classList.remove('hidden'); sOk();
}
const esc = (t) => String(t).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
function renderModal() {
  const box = $('#mitems'); box.innerHTML = '';
  state.modal.forEach((m, i) => { const d = document.createElement('div'); d.className = 'mi' + (i === state.modalIdx ? ' sel' : ''); d.innerHTML = (m.swatch ? `<i class="sw" style="background:linear-gradient(135deg,${m.swatch.join(',')})"></i>` : '') + (m.checked !== undefined ? `<span class="cb">${m.checked ? '&#9745;' : '&#9744;'}</span> ` : '') + esc(m.label) + (m.sub ? `<small>${esc(m.sub)}</small>` : ''); box.appendChild(d); });
  const cur = box.children[state.modalIdx]; if (cur && cur.scrollIntoView) cur.scrollIntoView({ block: 'nearest' });
}
function closeModal() { const c = state.modalCancel; state.modalCancel = null; state.zone = 'row'; $('#modal').classList.add('hidden'); $('#modal').classList.remove('peek'); updateSelection(); renderTabs(); if (c) c(); }

function gotoTab(n) { state.tab = n; renderRow(); renderTabs(); }
function focus(zone) { state.zone = zone; updateSelection(); renderTabs(); }

// ---------- navigation ----------
function nav(dir) {
  const z = state.zone;
  if (z === 'spot') return spotNav(dir);
  if (z === 'cc') {
    const n = state.cc.items.length;
    if (dir === 'left') state.cc.idx = (state.cc.idx + n - 1) % n;
    if (dir === 'right') state.cc.idx = (state.cc.idx + 1) % n;
    renderCC(); sMove(); return;
  }
  if (z === 'modal') {
    if (dir === 'up') state.modalIdx = (state.modalIdx + state.modal.length - 1) % state.modal.length;
    if (dir === 'down') state.modalIdx = (state.modalIdx + 1) % state.modal.length;
    renderModal(); sMove(); { const pm = state.modal[state.modalIdx]; if (pm && pm.preview) pm.preview(); } return;
  }
  if (z === 'row') {
    const t = state.tabs[state.tab]; const n = currentList().length; const i = state.idx[t.key] || 0;
    if (dir === 'left' && i > 0) { state.idx[t.key] = i - 1; sMove(); updateSelection(); }
    else if (dir === 'right' && i < n - 1) { state.idx[t.key] = i + 1; sMove(); updateSelection(); }
    else if (dir === 'up') { sMove(); if (state.tab === SETTINGS_TAB) { state.top = TOP.indexOf('gear'); focus('top'); } else focus('tabs'); }
    return;
  }
  if (z === 'tabs') {
    if (dir === 'left' && state.tab > 0) { state.tab--; sTab(); renderRow(); renderTabs(); }
    else if (dir === 'right' && state.tab < LAST_TAB) { state.tab++; sTab(); renderRow(); renderTabs(); }
    else if (dir === 'right') { state.top = 0; sMove(); focus('top'); }
    else if (dir === 'down') { sMove(); focus('row'); }
    return;
  }
  if (z === 'top') {
    if (dir === 'left' && state.top > 0) { state.top--; sMove(); renderTabs(); }
    else if (dir === 'left') { sMove(); focus(state.tab === SETTINGS_TAB ? 'row' : 'tabs'); }
    else if (dir === 'right' && state.top < TOP.length - 1) { state.top++; sMove(); renderTabs(); }
    else if (dir === 'down') { sMove(); focus('row'); }
  }
}
function accept() {
  if (state.zone === 'spot') return spotAccept();
  if (state.zone === 'cc') { const it = state.cc.items[state.cc.idx]; sOk(); it.run(); return; }
  if (state.zone === 'modal') { const m = state.modal[state.modalIdx]; if (m.keep) { sOk(); m.run(); renderModal(); return; } state.modalCancel = null; closeModal(); sOk(); m.run(); return; }
  if (state.zone === 'top') {
    const k = TOP[state.top];
    if (k === 'power') return openPower();
    if (k === 'boost') return openBoost();
    if (k === 'gear') { sOk(); state.zone = 'row'; return gotoTab(SETTINGS_TAB); }
    if (k === 'search') return openSpot();
  }
  if (state.zone === 'tabs') return focus('row');
  activate();
}
function back() {
  sBack();
  if (state.zone === 'spot') return closeSpot();
  if (state.zone === 'cc') return closeCC();
  if (state.zone === 'modal') return closeModal();
  if (state.zone !== 'row') return focus('row');
  if (state.tab !== 0) gotoTab(0);
}
const cycleTab = (d) => { if (state.zone === 'modal') return; const n = Math.max(0, Math.min(LAST_TAB, (state.tab === SETTINGS_TAB ? 0 : state.tab) + d)); if (n !== state.tab) { sTab(); gotoTab(n); } };

addEventListener('keydown', (e) => {
  const k = e.key;
  if (state.zone === 'spot') { spotKey(e); return; }
  if (k === 'ArrowLeft') nav('left'); else if (k === 'ArrowRight') nav('right'); else if (k === 'ArrowUp') nav('up'); else if (k === 'ArrowDown') nav('down');
  else if (k === 'Enter' || k === ' ') accept(); else if (k === 'Escape' || k === 'Backspace') back();
  else if (k === 'F1' || k === 'Tab') { e.preventDefault(); if (state.zone === 'cc') closeCC(); else state.zone === 'modal' ? closeModal() : openPower(); }
  else if ((k === 'c' || k === 'C' || k === 'F4') && state.zone !== 'modal') toggleCC();
  else if ((k === 'o' || k === 'O' || k === 'F2') && state.zone === 'row') openOptions();
  else if ((k === 'b' || k === 'B' || k === 'F3') && state.zone !== 'modal') openBoost();
  else if (k === 'PageUp') cycleTab(-1); else if (k === 'PageDown') cycleTab(1);
  else if ((k === '/' || ((e.ctrlKey || e.metaKey) && (k === 'k' || k === 'K'))) && state.zone !== 'modal' && state.zone !== 'cc') openSpot();
  else return;
  e.preventDefault();
});

// ---------- gamepad ----------
const held = {}; const repeatAt = {};
function press(name, down, fn) {
  const now = performance.now();
  if (down) {
    if (!held[name]) { held[name] = true; repeatAt[name] = now + 380; fn(); }
    else if (now >= repeatAt[name]) { repeatAt[name] = now + 110; fn(); }
  } else held[name] = false;
}
// Native (XInput) controllers arrive from the server as a stream, so they work without any browser button-press ritual.
state.xpads = [];
function connectPadStream() {
  try { const es = new EventSource('/api/pad/stream'); es.onmessage = (e) => { try { state.xpads = JSON.parse(e.data).pads || []; updatePadIcon(activePads()); } catch {} }; } catch {}
}
const XMAP = [[0x1000, 0], [0x2000, 1], [0x4000, 2], [0x8000, 3], [0x0100, 4], [0x0200, 5], [0x0020, 8], [0x0010, 9], [0x0040, 10], [0x0080, 11], [0x0001, 12], [0x0002, 13], [0x0004, 14], [0x0008, 15]];   // Guide (0x400) is handled by the helper
function xpadToPad(x) {
  const buttons = Array.from({ length: 17 }, () => ({ pressed: false, value: 0 }));
  for (const [m, i] of XMAP) if (x.b & m) buttons[i] = { pressed: true, value: 1 };
  buttons[6] = { pressed: x.lt > 30, value: x.lt / 255 }; buttons[7] = { pressed: x.rt > 30, value: x.rt / 255 };
  return { index: 100 + x.i, id: '', xinput: true, buttons, axes: [x.lx / 32768, -x.ly / 32768, x.rx / 32768, -x.ry / 32768] };
}
function browserPads() { return navigator.getGamepads ? [...navigator.getGamepads()].filter(Boolean) : []; }
// XInput pads when present (native, reliable); otherwise the browser's standard-mapped pads (DualShock/DualSense/Switch Pro...).
function activePads() { return state.xpads.length ? state.xpads.map(xpadToPad) : browserPads().filter(p => p.mapping === 'standard'); }

// ---- which controller is it? (picks the icon shown at the top right) ----
function padKind(id) {
  const s = (id || '').toLowerCase();
  const m = s.match(/vendor:\s*([0-9a-f]{4})/) || s.match(/\b([0-9a-f]{4})-[0-9a-f]{4}\b/); const v = m ? m[1] : '';
  if (v === '054c' || /dualsense|dualshock|wireless controller|playstation|\bps[345]\b/.test(s)) return 'playstation';
  if (v === '057e' || /pro controller|joy-?con|nintendo|switch/.test(s)) return 'switch';
  if (v === '28de' || /steam|deck/.test(s)) return 'steam';
  if (v === '045e' || /xbox|xinput|8bitdo|powera|hori|x-box/.test(s)) return 'xbox';
  return s ? 'generic' : 'xbox';
}
function padName(p) {
  const raw = (p.xinput ? (browserPads()[0] || {}).id : p.id) || '';
  return raw.replace(/\s*\(.*$/, '').replace(/^[0-9a-f]{4}-[0-9a-f]{4}-/i, '') || 'Controller';
}
const PADSVG = {
  xbox: '<path d="M9 3.5h14c3 0 4.6 2.2 5.6 6.4l1.5 6.2c.6 2.7-.8 4.4-2.8 4.4-1.5 0-2.5-.9-3.5-2.2L22 16H10l-1.8 2.3c-1 1.3-2 2.2-3.5 2.2-2 0-3.4-1.7-2.8-4.4l1.5-6.2C4.4 5.7 6 3.5 9 3.5z"/><circle cx="10.5" cy="9" r="2.2"/><circle cx="19.5" cy="14" r="1.9"/><path d="M12.2 12.6v3.6M10.4 14.4H14"/><circle class="fl" cx="22.6" cy="7" r=".9"/><circle class="fl" cx="22.6" cy="10.8" r=".9"/><circle class="fl" cx="20.7" cy="8.9" r=".9"/><circle class="fl" cx="24.5" cy="8.9" r=".9"/><circle cx="16" cy="6.4" r="1.2"/>',
  playstation: '<path d="M9.5 3.5h13c3 0 4.6 2.2 5.6 6.4l1.6 6.4c.6 2.7-.8 4.2-2.8 4.2-1.6 0-2.6-1-3.4-2.4L21.6 15H10.4l-2 2.7c-.8 1.4-1.8 2.4-3.4 2.4-2 0-3.4-1.5-2.8-4.2l1.6-6.4C4.9 5.7 6.5 3.5 9.5 3.5z"/><rect x="12" y="5" width="8" height="4.4" rx="1.4"/><circle cx="11" cy="14" r="2"/><circle cx="21" cy="14" r="2"/><path d="M8.2 6.9v3.4M6.5 8.6h3.4"/><circle class="fl" cx="24" cy="6.6" r=".8"/><circle class="fl" cx="24" cy="10.4" r=".8"/><circle class="fl" cx="22.1" cy="8.5" r=".8"/><circle class="fl" cx="25.9" cy="8.5" r=".8"/>',
  switch: '<path d="M9 3.5h14c3 0 4.6 2.2 5.6 6.4l1.5 6.2c.6 2.7-.8 4.4-2.8 4.4-1.5 0-2.5-.9-3.5-2.2L22 16H10l-1.8 2.3c-1 1.3-2 2.2-3.5 2.2-2 0-3.4-1.7-2.8-4.4l1.5-6.2C4.4 5.7 6 3.5 9 3.5z"/><circle cx="10.2" cy="9" r="2.1"/><circle cx="19.4" cy="14.2" r="2.1"/><path d="M13.3 11.2v4.4M11.1 13.4h4.4"/><circle class="fl" cx="22.6" cy="6.6" r=".9"/><circle class="fl" cx="22.6" cy="10.4" r=".9"/><circle class="fl" cx="20.7" cy="8.5" r=".9"/><circle class="fl" cx="24.5" cy="8.5" r=".9"/><rect x="14" y="6" width="1.6" height="1.6" rx=".3"/><circle cx="17.6" cy="6.8" r=".9"/>',
  steam: '<rect x="2.5" y="4" width="27" height="14" rx="5.5"/><circle cx="8" cy="9" r="2.2"/><circle cx="24" cy="13" r="2.2"/><rect x="11" y="10.6" width="3.6" height="3.6" rx="1.4"/><rect x="17.4" y="7.8" width="3.6" height="3.6" rx="1.4"/><circle class="fl" cx="24" cy="7" r=".8"/><circle class="fl" cx="22" cy="9" r=".8"/><circle class="fl" cx="26" cy="9" r=".8"/>',
  generic: '<rect x="2" y="5" width="28" height="13" rx="6.5"/><path d="M8 8.6v5.8M5.1 11.5h5.8"/><circle class="fl" cx="21" cy="10.4" r="1"/><circle class="fl" cx="24.6" cy="13" r="1"/>',
};
let padIconKey = null;
function updatePadIcon(pads) {
  const kinds = pads.slice(0, 4).map(p => padKind(p.xinput ? (browserPads()[0] || {}).id : p.id));
  const key = kinds.join('|') + '#' + (pads[0] ? padName(pads[0]) : '');
  if (key === padIconKey) return; padIconKey = key;
  const el = $('#pad'); el.classList.toggle('on', pads.length > 0);
  el.innerHTML = (kinds.length ? kinds : ['generic']).map(k => `<svg viewBox="0 0 32 22">${PADSVG[k] || PADSVG.generic}</svg>`).join('');
  el.title = pads.length ? pads.map(padName).join(', ') : 'No controller';
}
const seenPads = new Set();
function pollPad() {
  // Only real, standard-mapped pads count (virtual HID devices often report stuck buttons).
  const pads = activePads();
  updatePadIcon(pads);
  for (const p of pads) {
    if (p.xinput && !document.hasFocus()) continue;   // the native feed must not drive the dashboard while a game or app has focus
    const b = (i) => p.buttons[i] && p.buttons[i].pressed;
    // Anything already held when a pad is first seen must be released before it counts.
    if (!seenPads.has(p.index)) {
      seenPads.add(p.index);
      ['l', 'r', 'u', 'd', 'a', 'b', 's', 'lb', 'rb', 'x', 'y', 'g'].forEach(k => { held[k] = true; repeatAt[k] = Infinity; });
    }
    const ax = Math.abs(p.axes[0] || 0) < 0.2 ? 0 : p.axes[0] || 0, ay = Math.abs(p.axes[1] || 0) < 0.2 ? 0 : p.axes[1] || 0;
    press('l', b(14) || ax < -0.55, () => nav('left'));
    press('r', b(15) || ax > 0.55, () => nav('right'));
    press('u', b(12) || ay < -0.55, () => nav('up'));
    press('d', b(13) || ay > 0.55, () => nav('down'));
    press('a', b(0), accept);
    press('b', b(1), back);
    press('s', b(9), () => state.zone === 'cc' ? closeCC() : state.zone === 'modal' ? closeModal() : state.zone === 'spot' ? closeSpot() : openPower());
    press('g', b(16), toggleCC);
    press('y', b(3), () => { if (state.zone === 'row') openOptions(); });
    press('x', b(2), () => { if (state.zone === 'spot') spotBackspace(); else if (state.zone !== 'modal') openBoost(); });
    press('lb', b(4), () => cycleTab(-1));
    press('rb', b(5), () => cycleTab(1));
  }
  requestAnimationFrame(pollPad);
}


// ---------- multi-monitor layout ----------
// With ?span=1 the window covers the whole virtual desktop: the main UI sits on the primary monitor,
// the other monitor shows a companion screen, and the animated background flows across both.
const L = { U: innerHeight / 100, UW: innerWidth / 100, span: false };
async function layout() {
  const root = document.documentElement.style, p = $('#p'), s = $('#s');
  let scr = null;
  if (new URLSearchParams(location.search).get('span') === '1') {
    try { scr = await api('/api/screens'); } catch {}
  }
  if (scr && scr.virtual && scr.screens && scr.screens.length > 1) {
    const k = innerWidth / scr.virtual.w;                      // window -> virtual desktop scale
    const rect = (m) => ({ x: (m.x - scr.virtual.x) * k, y: (m.y - scr.virtual.y) * k, w: m.w * k, h: m.h * k });
    const pri = rect(scr.screens.find(m => m.primary) || scr.screens[0]);
    const sec = rect(scr.screens.find(m => !m.primary) || scr.screens[1]);
    Object.assign(p.style, { left: pri.x + 'px', top: pri.y + 'px', width: pri.w + 'px', height: pri.h + 'px' });
    Object.assign(s.style, { left: sec.x + 'px', top: sec.y + 'px', width: sec.w + 'px', height: sec.h + 'px' });
    L.U = pri.h / 100; L.UW = pri.w / 100; L.span = true;
    // companion screen text scales to ITS height
    s.style.setProperty('--u', (sec.h / 100) + 'px'); s.style.setProperty('--uw', (sec.w / 100) + 'px');
  } else {
    Object.assign(p.style, { left: '0px', top: '0px', width: '100vw', height: '100vh' });
    L.U = innerHeight / 100; L.UW = innerWidth / 100; L.span = false;
  }
  document.body.classList.toggle('span', L.span);
  root.setProperty('--u', L.U + 'px'); root.setProperty('--uw', L.UW + 'px');
  if (state.tabs.length) { updateSelection(true); }
  if (window.__waveResize) window.__waveResize();
}

function renderCompanion(it, key) {
  const hero = $('#hero');
  if (!L.span || !it || key !== 'games' || it.kind === 'discord') { hero.classList.remove('on'); return; }
  hero.classList.add('on');
  $('#scover').style.backgroundImage = it._art ? `url("${it._art}")` : 'none';
  $('#stitle').textContent = it.name; $('#ssub').textContent = it.sub || '';
  $('#sstats').innerHTML = `<div><small>Installed size</small>${fmtSize(it.size)}</div><div><small>Last updated</small>${fmtDate(it.upd)}</div>`;
}

// ---------- boot ----------
function tickClock() { const d = new Date(); const t = d.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }); $('#clock').textContent = t; $('#sclock').textContent = t; $('#sdate').textContent = d.toLocaleDateString([], { weekday: 'long', month: 'long', day: 'numeric' }); }

async function boot() {
  tickClock(); setInterval(tickClock, 15000);
  state.token = (await api('/api/token')).token;
  state.catalog = await api('/api/catalog');
  $('#avatar').textContent = (state.catalog.user || 'P')[0].toUpperCase();
  state.tabs = [
    { key: 'games', name: 'Games', items: state.catalog.games },
    { key: 'media', name: 'Media', items: state.catalog.media },
    { key: 'apps', name: 'Apps', items: state.catalog.apps },
    { key: 'settings', name: 'Settings', items: settingsItems() },
  ];
  if (!state.catalog.games.length) state.tab = 1;
  state.tabs.forEach(t => state.idx[t.key] = 0);
  await layout();
  renderTabs(); renderRow();
  setTimeout(() => { $('#splash').classList.add('gone'); sBoot(); }, 1400);
  pollPad();
  addEventListener('resize', () => layout());
  initMouse(); connectPadStream();
  pollMode(); setInterval(pollMode, 2000);
  addEventListener('pointerdown', () => { if (actx && actx.state === 'suspended') actx.resume(); }, { once: true });
}
boot().catch(err => { document.body.insertAdjacentHTML('beforeend', `<pre style="position:fixed;z-index:200;top:20px;left:20px;color:#fff">Dashboard failed: ${err}</pre>`); });


// ---------- mouse support ----------
// Click a tab / icon / tile / button; click a tile once to select it, again to launch; wheel scrolls the row;
// the pointer hides itself after a few idle seconds (PS5 style) and reappears on movement.
function initMouse() {
  const selectIdx = (i) => { const t = state.tabs[state.tab]; if (state.zone !== 'row') state.zone = 'row'; if (state.idx[t.key] !== i) { state.idx[t.key] = i; sMove(); } updateSelection(); renderTabs(); };
  $('#tabs').addEventListener('click', (e) => {
    const el = e.target.closest('.tab'); if (!el) return; const i = [...$('#tabs').children].indexOf(el);
    if (i >= 0 && i !== state.tab) { state.zone = 'row'; sTab(); gotoTab(i); } else focus('row');
  });
  $('#searchbtn').addEventListener('click', () => { if (state.zone !== 'modal' && state.zone !== 'cc') openSpot(); });
  $('#gearbtn').addEventListener('click', () => { sOk(); state.zone = 'row'; gotoTab(SETTINGS_TAB); });
  $('#powerbtn').addEventListener('click', openPower);
  // Drag a tile: drop between tiles to reorder, or on a tab (Games / Media / Apps) to move it to that category.
  let drag = null, dragEnd = 0;
  const dl = document.createElement('div'); dl.id = 'dropline'; document.body.appendChild(dl);
  $('#row').addEventListener('pointerdown', (e) => {
    if (e.button !== 0 || state.zone === 'modal' || state.zone === 'cc') return;
    const el = e.target.closest('.tile'); if (!el) return; const t = state.tabs[state.tab]; if (!TABKEYS.includes(t.key)) return;
    const i = [...$('#row').children].indexOf(el), it = t.items[i]; if (!it) return;
    drag = { el, i, it, x0: e.clientX, y0: e.clientY, on: false, ghost: null, over: -1, to: i };
  });
  addEventListener('pointermove', (e) => {
    if (!drag) return;
    if (!drag.on) {
      if (Math.hypot(e.clientX - drag.x0, e.clientY - drag.y0) < 12) return;
      drag.on = true; state.zone = 'row';
      const g = document.createElement('div'); g.id = 'ghost'; g.innerHTML = drag.el.querySelector('.art').outerHTML; document.body.appendChild(g); drag.ghost = g;
      drag.el.classList.add('dragging'); document.body.classList.add('dragging');
    }
    drag.ghost.style.left = e.clientX + 'px'; drag.ghost.style.top = e.clientY + 'px';
    const under = document.elementFromPoint(e.clientX, e.clientY), tabEl = under && under.closest ? under.closest('.tab') : null;
    const ti = tabEl ? [...$('#tabs').children].indexOf(tabEl) : -1;
    drag.over = (ti >= 0 && ti <= LAST_TAB && ti !== state.tab) ? ti : -1;
    [...$('#tabs').children].forEach((c, n) => c.classList.toggle('droptarget', n === drag.over));
    if (drag.over >= 0) { dl.style.display = 'none'; return; }
    const others = [...$('#row').children].filter(c => c !== drag.el), rr = $('#rowwrap').getBoundingClientRect();
    if (e.clientY < rr.top - 40 || e.clientY > rr.bottom + 40) { dl.style.display = 'none'; drag.to = null; return; }
    let k = 0; for (const c of others) { const r = c.getBoundingClientRect(); if (e.clientX > r.left + r.width / 2) k++; }
    drag.to = k;
    const x = k === 0 ? (others[0] ? others[0].getBoundingClientRect().left - L.U * 1.1 : rr.left) : others[k - 1].getBoundingClientRect().right + L.U * 1.1;
    dl.style.display = 'block'; dl.style.left = x + 'px'; dl.style.top = (rr.top + L.U * 1.2) + 'px'; dl.style.height = (L.U * 15.5) + 'px';
  });
  addEventListener('pointerup', () => {
    if (!drag) return; const d = drag; drag = null; if (!d.on) return;
    dragEnd = performance.now(); d.ghost.remove(); d.el.classList.remove('dragging'); document.body.classList.remove('dragging'); dl.style.display = 'none';
    [...$('#tabs').children].forEach(c => c.classList.remove('droptarget'));
    if (d.over >= 0) moveToTab(d.it, state.tabs[d.over].key); else if (d.to !== null && d.to !== d.i) moveWithin(d.i, d.to);
  });
  $('#row').addEventListener('click', (e) => {
    if (performance.now() - dragEnd < 300) return;
    const el = e.target.closest('.tile'); if (!el) return;
    const i = [...$('#row').children].indexOf(el); const t = state.tabs[state.tab];
    if (i === (state.idx[t.key] || 0) && state.zone === 'row') activate(); else selectIdx(i);
  });
  $('#play').addEventListener('click', () => { if (state.zone === 'row') activate(); });
  document.querySelector('.round').addEventListener('click', () => { if (state.zone === 'row') openOptions(); });
  $('#ccrow').addEventListener('click', (e) => { const el = e.target.closest('.ccb'); if (!el) return; state.cc.idx = [...$('#ccrow').children].indexOf(el); accept(); });
  $('#ccrow').addEventListener('mousemove', (e) => { const el = e.target.closest('.ccb'); if (!el) return; const i = [...$('#ccrow').children].indexOf(el); if (i !== state.cc.idx) { state.cc.idx = i; renderCC(); } });
  $('#cc').addEventListener('click', (e) => { if (e.target.id === 'cc') { sBack(); closeCC(); } });
  $('#avatar').addEventListener('click', toggleCC);
  $('#pad').addEventListener('click', toggleCC);
  // Guide button (seen by the hotkey helper) -> toggle the control center
  (async () => { let last = null; for (;;) { try { const r = await api('/api/guide'); if (last !== null && r.n !== last) toggleCC(); last = r.n; } catch {} await new Promise(r => setTimeout(r, 350)); } })();
  $('#boostbtn').addEventListener('click', () => { if (state.zone !== 'modal') openBoost(); });
  $('#stage').addEventListener('wheel', (e) => {
    if (state.zone === 'modal') return;
    e.preventDefault(); const d = (Math.abs(e.deltaX) > Math.abs(e.deltaY) ? e.deltaX : e.deltaY);
    if (Math.abs(d) < 4) return;
    if (state.zone !== 'row') state.zone = 'row';
    nav(d > 0 ? 'right' : 'left');
  }, { passive: false });
  // power menu
  $('#mitems').addEventListener('mousemove', (e) => { const el = e.target.closest('.mi'); if (!el) return; const i = [...$('#mitems').children].indexOf(el); if (i !== state.modalIdx) { state.modalIdx = i; renderModal(); const pm = state.modal[i]; if (pm && pm.preview) pm.preview(); } });
  $('#mitems').addEventListener('click', (e) => { const el = e.target.closest('.mi'); if (!el) return; state.modalIdx = [...$('#mitems').children].indexOf(el); accept(); });
  $('#modal').addEventListener('click', (e) => { if (e.target.id === 'modal') { sBack(); closeModal(); } });
  // hide the pointer when idle
  let idle; const wake = () => { document.body.classList.remove('nocursor'); clearTimeout(idle); idle = setTimeout(() => document.body.classList.add('nocursor'), 3500); };
  addEventListener('mousemove', wake); addEventListener('mousedown', wake); wake();
}
