'use strict';
// Animated themes for the dashboard background. Every theme is drawn at low resolution on one canvas and
// upscaled by CSS (soft, cheap on the GPU). Pick one in Settings > Themes. Original artwork, all procedural.
(function () {
  const cv = document.getElementById('wave');
  const ctx = cv.getContext('2d');
  let W = 640, H = 360;
  const rnd = Math.random, TAU = Math.PI * 2;
  // Canvas keeps the window's aspect ratio (wide when spanning two monitors) so shapes are never stretched.
  function resize() { W = 640 * Math.max(1, innerWidth / innerHeight) / (16 / 9); W = Math.round(Math.max(640, W)); H = Math.round(W * innerHeight / innerWidth); cv.width = W; cv.height = H; }
  resize();

  const list = [];
  const def = (t) => list.push(t);
  const fillBase = (c) => { ctx.globalCompositeOperation = 'source-over'; ctx.globalAlpha = 1; ctx.fillStyle = c; ctx.fillRect(0, 0, W, H); };
  const vgrad = (stops) => { const g = ctx.createLinearGradient(0, 0, 0, H); stops.forEach(([o, c]) => g.addColorStop(o, c)); return g; };
  const glow = (x, y, r, rgb, a) => { const g = ctx.createRadialGradient(x, y, 0, x, y, r); g.addColorStop(0, `rgba(${rgb},${a})`); g.addColorStop(1, `rgba(${rgb},0)`); ctx.fillStyle = g; ctx.fillRect(x - r, y - r, r * 2, r * 2); };

  // 1 ------------------------------------------------------------------ Pulse Blue (flowing light ribbons)
  { let ribbons, dots;
    def({ id: 'ribbons', name: 'Pulse Blue', desc: 'Flowing light ribbons and drifting bokeh', acc: '110,180,255', base: '#020612', swatch: ['#020612', '#0a3070', '#5aa0ff'],
      init() {
        ribbons = []; for (let i = 0; i < 7; i++) ribbons.push({ y: 0.38 + i * 0.075, amp: 26 + i * 6, k1: 0.006 + i * 0.0007, k2: 0.013 - i * 0.0006, s1: 0.00028 + i * 0.00004, s2: -(0.00021 + i * 0.00003), ph: i * 1.7, thick: 70 + i * 16, hue: 205 + i * 5, a: 0.10 - i * 0.008 });
        dots = []; for (let i = 0; i < 110; i++) dots.push({ x: rnd() * W, y: rnd() * H, r: 0.6 + rnd() * 2.4, vx: 0.01 + rnd() * 0.05, vy: -0.01 - rnd() * 0.04, tw: rnd() * 6.28, a: 0.15 + rnd() * 0.5 });
      },
      draw(now) {
        const g = ctx.createLinearGradient(0, 0, W * 0.4, H); g.addColorStop(0, '#020612'); g.addColorStop(0.55, '#06193f'); g.addColorStop(1, '#0a3070');
        ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
        glow(W * (0.7 + 0.12 * Math.sin(now * 0.00017)), H * (0.1 + 0.08 * Math.cos(now * 0.00013)), W * 0.7, '70,150,255', 0.34);
        ctx.globalCompositeOperation = 'lighter';
        for (const r of ribbons) {
          ctx.beginPath();
          for (let x = 0; x <= W; x += 8) { const y = H * r.y + r.amp * Math.sin(x * r.k1 + now * r.s1 + r.ph) + r.amp * 0.55 * Math.sin(x * r.k2 + now * r.s2 + r.ph * 2.1); x === 0 ? ctx.moveTo(x, y) : ctx.lineTo(x, y); }
          for (let x = W; x >= 0; x -= 8) ctx.lineTo(x, H * r.y + r.thick + r.amp * Math.sin(x * r.k1 * 1.1 + now * r.s1 * 0.8 + r.ph + 1.2) + r.amp * 0.5 * Math.sin(x * r.k2 + now * r.s2 + r.ph * 1.4));
          ctx.closePath();
          const lg = ctx.createLinearGradient(0, H * r.y - 30, 0, H * r.y + r.thick + 40);
          lg.addColorStop(0, `hsla(${r.hue},90%,65%,0)`); lg.addColorStop(0.45, `hsla(${r.hue},90%,62%,${r.a})`); lg.addColorStop(1, `hsla(${r.hue + 15},90%,55%,0)`);
          ctx.fillStyle = lg; ctx.fill();
        }
        for (const d of dots) { d.x += d.vx; d.y += d.vy; if (d.x > W + 5) d.x = -5; if (d.y < -5) d.y = H + 5; ctx.fillStyle = `rgba(190,220,255,${d.a * (0.55 + 0.45 * Math.sin(now * 0.001 + d.tw))})`; ctx.beginPath(); ctx.arc(d.x, d.y, d.r, 0, TAU); ctx.fill(); }
      } });
  }

  // 2 ------------------------------------------------------------------ Aurora (northern lights over mountains)
  { let stars, curt, ridge;
    def({ id: 'aurora', name: 'Aurora', desc: 'Northern lights rippling over a snowy ridge', acc: '90,255,190', base: '#010812', swatch: ['#010812', '#0b6b5a', '#7dffc8'],
      init() {
        stars = []; for (let i = 0; i < 170; i++) stars.push({ x: rnd() * W, y: rnd() * H * 0.7, r: 0.4 + rnd() * 1.1, tw: rnd() * 6.28 });
        curt = [150, 165, 182, 128, 285].map((h, i) => { const g = ctx.createLinearGradient(0, H * 0.05, 0, H * 0.75); g.addColorStop(0, `hsla(${h},100%,60%,0)`); g.addColorStop(0.45, `hsla(${h},100%,60%,.55)`); g.addColorStop(0.75, `hsla(${h + 12},100%,72%,1)`); g.addColorStop(1, `hsla(${h + 20},100%,60%,0)`); return { g, base: 0.5 + i * 0.035, s: 0.8 + i * 0.25, ph: i * 2.3 }; });
        ridge = []; for (let x = 0; x <= W; x += 6) ridge.push(H * 0.86 - 22 * Math.abs(Math.sin(x * 0.011 + 1)) - 12 * Math.sin(x * 0.037) - 6 * Math.sin(x * 0.09));
      },
      draw(now) {
        ctx.fillStyle = vgrad([[0, '#010610'], [0.6, '#03202a'], [1, '#06303a']]); ctx.fillRect(0, 0, W, H);
        for (const s of stars) { ctx.fillStyle = `rgba(220,240,255,${0.35 + 0.5 * Math.sin(now * 0.002 + s.tw)})`; ctx.fillRect(s.x, s.y, s.r, s.r); }
        ctx.globalCompositeOperation = 'lighter';
        for (const c of curt) {
          for (let x = 0; x < W; x += 3) {
            const n = Math.sin(x * 0.018 + now * 0.00045 * c.s + c.ph) + 0.6 * Math.sin(x * 0.041 - now * 0.0007 + c.ph * 2) + 0.4 * Math.sin(x * 0.007 + now * 0.0002);
            const h = H * 0.2 + H * 0.22 * (0.5 + 0.5 * Math.sin(n * 1.3)), yb = H * c.base + 14 * Math.sin(x * 0.01 + now * 0.0004 + c.ph);
            ctx.globalAlpha = Math.max(0, 0.09 + 0.2 * (0.5 + 0.5 * Math.sin(n * 2 + c.ph)));
            ctx.fillStyle = c.g; ctx.fillRect(x, yb - h, 3, h);
          }
        }
        ctx.globalAlpha = 1; ctx.globalCompositeOperation = 'source-over';
        ctx.fillStyle = '#01090c'; ctx.beginPath(); ctx.moveTo(0, H);
        ridge.forEach((y, i) => ctx.lineTo(i * 6, y)); ctx.lineTo(W, H); ctx.closePath(); ctx.fill();
      } });
  }

  // 3 ------------------------------------------------------------------ Synthwave (neon sun + scrolling grid)
  { let stars, mts;
    def({ id: 'synthwave', name: 'Synthwave', desc: 'Striped neon sun over an endless grid', acc: '255,70,190', base: '#0a0120', swatch: ['#0a0120', '#7a1fa2', '#ff2e97'],
      init() {
        stars = []; for (let i = 0; i < 90; i++) stars.push({ x: rnd() * W, y: rnd() * H * 0.5, r: 0.5 + rnd() * 1, tw: rnd() * 6.28 });
        mts = []; for (let x = 0; x <= W; x += 8) mts.push(14 + 18 * Math.abs(Math.sin(x * 0.02 + 2)) + 8 * Math.sin(x * 0.07));
      },
      draw(now) {
        const hz = H * 0.58;
        ctx.fillStyle = vgrad([[0, '#07001a'], [0.35, '#240a5c'], [0.58, '#a21caf'], [0.581, '#12002b'], [1, '#1e0650']]); ctx.fillRect(0, 0, W, H);
        for (const s of stars) { ctx.fillStyle = `rgba(255,230,255,${0.3 + 0.5 * Math.sin(now * 0.002 + s.tw)})`; ctx.fillRect(s.x, s.y, s.r, s.r); }
        const cx = W * 0.5, cy = hz - H * 0.06, R = H * 0.27;
        glow(cx, cy, R * 2.1, '255,60,160', 0.4);
        const sg = ctx.createLinearGradient(0, cy - R, 0, cy + R); sg.addColorStop(0, '#ffe66d'); sg.addColorStop(0.55, '#ff8a3d'); sg.addColorStop(1, '#ff2e97');
        ctx.save(); ctx.beginPath(); ctx.rect(0, 0, W, hz); ctx.clip(); ctx.beginPath(); ctx.arc(cx, cy, R, 0, TAU); ctx.fillStyle = sg; ctx.fill();
        ctx.fillStyle = '#2b0b5c'; const off = (now * 0.012) % 1;
        for (let i = 0; i < 6; i++) { const f = (i + off) / 6; const y = cy + R * (0.05 + f * 0.95), h = 1 + f * 5; ctx.fillRect(cx - R, y, R * 2, h); }
        ctx.restore();
        ctx.fillStyle = '#0d0225'; ctx.beginPath(); ctx.moveTo(0, hz); mts.forEach((m, i) => ctx.lineTo(i * 8, hz - m)); ctx.lineTo(W, hz); ctx.closePath(); ctx.fill();
        ctx.strokeStyle = 'rgba(255,90,210,.9)'; ctx.lineWidth = 1; ctx.beginPath(); ctx.moveTo(0, hz); ctx.lineTo(W, hz); ctx.stroke();
        ctx.lineWidth = 1; const sc = now * 0.00045;
        for (let i = 0; i < 16; i++) { const z = ((i / 16) + sc) % 1, y = hz + (H - hz) * z * z; ctx.strokeStyle = `rgba(255,70,200,${0.15 + z * 0.7})`; ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(W, y); ctx.stroke(); }
        for (let j = -18; j <= 18; j++) { ctx.strokeStyle = 'rgba(80,220,255,.55)'; ctx.beginPath(); ctx.moveTo(cx + j * W * 0.01, hz); ctx.lineTo(cx + j * W * 0.17, H); ctx.stroke(); }
        const hg = ctx.createLinearGradient(0, hz - 6, 0, hz + 30); hg.addColorStop(0, 'rgba(255,90,210,.45)'); hg.addColorStop(1, 'rgba(255,90,210,0)'); ctx.fillStyle = hg; ctx.fillRect(0, hz - 6, W, 36);
      } });
  }

  // 4 ------------------------------------------------------------------ Matrix (falling code)
  { let cols; const CH = 'ｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉ0123456789ABCDEFZ:.=*+-<>|';
    def({ id: 'matrix', name: 'Matrix', desc: 'Cascading green code, glowing heads and long trails', acc: '60,255,120', base: '#010a04', swatch: ['#010a04', '#0b5a22', '#7dff9a'],
      init() { fillBase('#010a04'); const n = Math.floor(W / 9); cols = []; for (let i = 0; i < n; i++) cols.push({ x: i * 9 + 4, y: rnd() * H, v: 2 + rnd() * 4, k: 0 }); },
      draw() {
        ctx.fillStyle = 'rgba(1,10,4,.14)'; ctx.fillRect(0, 0, W, H);
        ctx.font = '9px monospace'; ctx.textAlign = 'center';
        for (const c of cols) {
          c.y += c.v; const ch = CH[(rnd() * CH.length) | 0];
          ctx.fillStyle = 'rgba(190,255,205,.95)'; ctx.fillText(ch, c.x, c.y);
          ctx.fillStyle = 'rgba(40,230,90,.7)'; ctx.fillText(CH[(rnd() * CH.length) | 0], c.x, c.y - 9);
          if (c.y > H + 20 && rnd() > 0.96) { c.y = -10; c.v = 2 + rnd() * 4; }
        }
      } });
  }

  // 5 ------------------------------------------------------------------ Deep Ocean (god rays + bubbles)
  { let bub, rays, plank;
    def({ id: 'ocean', name: 'Deep Ocean', desc: 'Sunbeams sway through dark water, bubbles rise', acc: '60,200,230', base: '#01121f', swatch: ['#01121f', '#04507a', '#7fe3ff'],
      init() {
        bub = []; for (let i = 0; i < 70; i++) bub.push({ x: rnd() * W, y: rnd() * H, r: 0.8 + rnd() * 3, v: 0.25 + rnd() * 0.9, w: rnd() * 6.28, a: 0.15 + rnd() * 0.4 });
        rays = []; for (let i = 0; i < 7; i++) rays.push({ x: (i + 0.5) * W / 7 + (rnd() - 0.5) * 40, w: 14 + rnd() * 26, sl: 40 + rnd() * 60, ph: rnd() * 6.28, a: 0.05 + rnd() * 0.06 });
        plank = []; for (let i = 0; i < 90; i++) plank.push({ x: rnd() * W, y: rnd() * H, vx: 0.05 + rnd() * 0.15, vy: (rnd() - 0.5) * 0.05, a: 0.1 + rnd() * 0.3 });
      },
      draw(now) {
        ctx.fillStyle = vgrad([[0, '#0a6a96'], [0.3, '#05405f'], [0.7, '#02192b'], [1, '#00060d']]); ctx.fillRect(0, 0, W, H);
        ctx.globalCompositeOperation = 'lighter';
        for (const r of rays) {
          const sw = Math.sin(now * 0.0003 + r.ph) * 30, x0 = r.x + sw;
          const g = ctx.createLinearGradient(0, 0, 0, H * 0.95); g.addColorStop(0, `rgba(170,235,255,${r.a * 1.6})`); g.addColorStop(1, 'rgba(120,200,255,0)');
          ctx.fillStyle = g; ctx.beginPath(); ctx.moveTo(x0 - r.w * 0.3, 0); ctx.lineTo(x0 + r.w * 0.3, 0); ctx.lineTo(x0 + r.sl + r.w, H); ctx.lineTo(x0 + r.sl - r.w, H); ctx.closePath(); ctx.fill();
        }
        for (let y = 0; y < H * 0.2; y += 3) { ctx.fillStyle = `rgba(160,230,255,${0.03 + 0.03 * Math.sin(y * 0.5 + now * 0.002)})`; ctx.fillRect(0, y, W, 2); }
        for (const p of plank) { p.x += p.vx; p.y += p.vy; if (p.x > W) p.x = 0; ctx.fillStyle = `rgba(180,230,255,${p.a})`; ctx.fillRect(p.x, p.y, 1, 1); }
        ctx.globalCompositeOperation = 'source-over';
        for (const b of bub) {
          b.y -= b.v; b.x += Math.sin(now * 0.002 + b.w) * 0.3; if (b.y < -6) { b.y = H + 6; b.x = rnd() * W; }
          ctx.strokeStyle = `rgba(190,240,255,${b.a})`; ctx.lineWidth = 0.8; ctx.beginPath(); ctx.arc(b.x, b.y, b.r, 0, TAU); ctx.stroke();
          ctx.fillStyle = `rgba(255,255,255,${b.a * 0.7})`; ctx.fillRect(b.x - b.r * 0.4, b.y - b.r * 0.5, Math.max(1, b.r * 0.3), Math.max(1, b.r * 0.3));
        }
      } });
  }

  // 6 ------------------------------------------------------------------ Nebula (gas clouds, stars, shooting stars)
  { let stars, clouds, shoot;
    def({ id: 'nebula', name: 'Nebula', desc: 'Violet and magenta gas clouds with twinkling stars', acc: '190,110,255', base: '#04010c', swatch: ['#04010c', '#5b1a8c', '#ff6ad5'],
      init() {
        stars = []; for (let i = 0; i < 240; i++) stars.push({ x: rnd() * W, y: rnd() * H, r: 0.4 + rnd() * 1.3, tw: rnd() * 6.28, z: 0.2 + rnd() * 0.8 });
        clouds = [[285, 0.2], [315, 0.7], [255, 1.4], [335, 2.1], [200, 2.9], [270, 3.6], [300, 4.3]].map(([h, p], i) => ({ h, ph: p, sx: 0.00007 + i * 0.00002, sy: 0.00005 + i * 0.000025, r: W * (0.28 + (i % 3) * 0.06) }));
        shoot = null;
      },
      draw(now) {
        fillBase('#04010c');
        ctx.globalCompositeOperation = 'lighter';
        for (const c of clouds) { const x = W * 0.5 + Math.sin(now * c.sx + c.ph) * W * 0.34, y = H * 0.5 + Math.cos(now * c.sy + c.ph * 1.3) * H * 0.32; glow(x, y, c.r, hsl2rgb(c.h, 0.85, 0.5), 0.26); }
        for (const s of stars) { s.x -= 0.02 * s.z; if (s.x < 0) s.x = W; ctx.fillStyle = `rgba(235,225,255,${(0.3 + 0.6 * Math.sin(now * 0.0015 + s.tw)) * s.z})`; ctx.fillRect(s.x, s.y, s.r * s.z + 0.3, s.r * s.z + 0.3); }
        if (!shoot && rnd() < 0.006) shoot = { x: rnd() * W * 0.7 + W * 0.3, y: rnd() * H * 0.4, vx: -5 - rnd() * 3, vy: 2 + rnd() * 2, life: 1 };
        if (shoot) { const s = shoot; ctx.strokeStyle = `rgba(255,255,255,${s.life})`; ctx.lineWidth = 1.2; ctx.beginPath(); ctx.moveTo(s.x, s.y); ctx.lineTo(s.x - s.vx * 6, s.y - s.vy * 6); ctx.stroke(); s.x += s.vx; s.y += s.vy; s.life -= 0.03; if (s.life <= 0) shoot = null; }
      } });
  }
  function hsl2rgb(h, s, l) { const a = s * Math.min(l, 1 - l), f = (n) => { const k = (n + h / 30) % 12; return l - a * Math.max(-1, Math.min(k - 3, 9 - k, 1)); }; return `${Math.round(f(0) * 255)},${Math.round(f(8) * 255)},${Math.round(f(4) * 255)}`; }

  // 7 ------------------------------------------------------------------ Ember (rising sparks over lava glow)
  { let emb;
    def({ id: 'ember', name: 'Ember', desc: 'Sparks drift up from a glowing lava horizon', acc: '255,140,50', base: '#0b0200', swatch: ['#0b0200', '#7a1d00', '#ff9a3c'],
      init() { emb = []; for (let i = 0; i < 150; i++) emb.push(mk(true)); },
      draw(now) {
        ctx.fillStyle = vgrad([[0, '#050100'], [0.6, '#1c0600'], [1, '#4a1200']]); ctx.fillRect(0, 0, W, H);
        glow(W * 0.5, H * 1.02, W * 0.85, '255,90,20', 0.75 + 0.1 * Math.sin(now * 0.002));
        ctx.fillStyle = vgrad([[0.82, 'rgba(255,110,20,0)'], [1, 'rgba(255,150,40,.55)']]); ctx.beginPath(); ctx.moveTo(0, H);
        for (let x = 0; x <= W; x += 6) ctx.lineTo(x, H * 0.93 + 4 * Math.sin(x * 0.04 + now * 0.0012) + 3 * Math.sin(x * 0.11 - now * 0.002)); ctx.lineTo(W, H); ctx.closePath(); ctx.fill();
        ctx.globalCompositeOperation = 'lighter';
        for (const e of emb) {
          e.y -= e.v; e.x += Math.sin(now * 0.002 + e.w) * 0.35 + e.dx; e.l -= 0.0035; if (e.l <= 0 || e.y < -5) Object.assign(e, mk(false));
          ctx.fillStyle = `hsla(${14 + e.l * 30},100%,${45 + e.l * 25}%,${Math.max(0, e.l) * 0.9})`; ctx.beginPath(); ctx.arc(e.x, e.y, e.r * (0.5 + e.l * 0.6), 0, TAU); ctx.fill();
        }
      } });
    function mk(any) { return { x: rnd() * W, y: any ? rnd() * H : H + 4, v: 0.4 + rnd() * 1.3, dx: (rnd() - 0.4) * 0.12, w: rnd() * 6.28, r: 0.7 + rnd() * 1.9, l: 0.4 + rnd() * 0.6 }; }
  }

  // 8 ------------------------------------------------------------------ Sakura (petals at dusk)
  { let pet, stars;
    def({ id: 'sakura', name: 'Sakura', desc: 'Cherry petals on the evening breeze under a pink moon', acc: '255,150,190', base: '#150a2b', swatch: ['#150a2b', '#6b2a66', '#ffa6c9'],
      init() {
        pet = []; for (let i = 0; i < 70; i++) pet.push({ x: rnd() * W, y: rnd() * H, s: 2 + rnd() * 3.2, rot: rnd() * 6.28, vr: (rnd() - 0.5) * 0.05, vy: 0.25 + rnd() * 0.55, ph: rnd() * 6.28, a: 0.5 + rnd() * 0.5 });
        stars = []; for (let i = 0; i < 60; i++) stars.push({ x: rnd() * W, y: rnd() * H * 0.5, tw: rnd() * 6.28 });
      },
      draw(now) {
        ctx.fillStyle = vgrad([[0, '#120726'], [0.5, '#3b1b55'], [1, '#c0527a']]); ctx.fillRect(0, 0, W, H);
        for (const s of stars) { ctx.fillStyle = `rgba(255,230,245,${0.25 + 0.35 * Math.sin(now * 0.0017 + s.tw)})`; ctx.fillRect(s.x, s.y, 1, 1); }
        const mx = W * 0.78, my = H * 0.26; glow(mx, my, H * 0.5, '255,170,210', 0.3);
        ctx.fillStyle = 'rgba(255,238,245,.95)'; ctx.beginPath(); ctx.arc(mx, my, H * 0.085, 0, TAU); ctx.fill();
        ctx.strokeStyle = '#0d0418'; ctx.lineCap = 'round'; ctx.lineWidth = 5; ctx.beginPath(); ctx.moveTo(-10, H * 0.2); ctx.bezierCurveTo(W * 0.1, H * 0.02, W * 0.22, H * 0.16, W * 0.38, H * 0.04); ctx.stroke();
        ctx.lineWidth = 2.2; ctx.beginPath(); ctx.moveTo(W * 0.12, H * 0.09); ctx.lineTo(W * 0.16, H * 0.22); ctx.moveTo(W * 0.27, H * 0.1); ctx.lineTo(W * 0.3, H * 0.2); ctx.stroke();
        ctx.fillStyle = 'rgba(255,160,200,.9)'; for (const [bx, by] of [[0.16, 0.22], [0.3, 0.2], [0.38, 0.04], [0.2, 0.08], [0.06, 0.12], [0.33, 0.1]]) for (let k = 0; k < 5; k++) { ctx.beginPath(); ctx.arc(W * bx + Math.cos(k * 1.256) * 3, H * by + Math.sin(k * 1.256) * 3, 2.2, 0, TAU); ctx.fill(); }
        const wind = 0.6 + 0.5 * Math.sin(now * 0.0004);
        for (const p of pet) {
          p.y += p.vy; p.x += wind * 0.9 + Math.sin(now * 0.0015 + p.ph) * 0.5; p.rot += p.vr; if (p.y > H + 8 || p.x > W + 10) { p.y = -8; p.x = rnd() * W * 0.9 - 20; }
          ctx.save(); ctx.translate(p.x, p.y); ctx.rotate(p.rot); ctx.scale(1, 0.55 + 0.45 * Math.sin(now * 0.002 + p.ph));
          ctx.fillStyle = `rgba(255,${170 + ((p.ph * 10) | 0) % 50},${205 + ((p.ph * 7) | 0) % 40},${p.a})`; ctx.beginPath(); ctx.ellipse(0, 0, p.s, p.s * 0.6, 0, 0, TAU); ctx.fill(); ctx.restore();
        }
      } });
  }

  // 9 ------------------------------------------------------------------ Hyperspace (warp-speed star streaks)
  { let st;
    def({ id: 'warp', name: 'Hyperspace', desc: 'Stars streak past as you jump to light speed', acc: '140,170,255', base: '#02030c', swatch: ['#02030c', '#1a2c8c', '#bcd0ff'],
      init() { fillBase('#02030c'); st = []; for (let i = 0; i < 280; i++) st.push({ x: (rnd() - 0.5) * 2, y: (rnd() - 0.5) * 2, z: rnd() * 1.2 + 0.05, px: null, py: null }); },
      draw(now) {
        ctx.fillStyle = 'rgba(2,3,12,.3)'; ctx.fillRect(0, 0, W, H);
        glow(W / 2, H / 2, W * 0.35, '60,90,255', 0.1 + 0.05 * Math.sin(now * 0.001));
        const v = 0.008 + 0.012 * (0.5 + 0.5 * Math.sin(now * 0.00035)), k = W * 0.42;
        ctx.globalCompositeOperation = 'lighter';
        for (const s of st) {
          s.z -= v; const sx = W / 2 + s.x / s.z * k * 0.5, sy = H / 2 + s.y / s.z * k * 0.5;
          if (s.z <= 0.03 || sx < 0 || sx > W || sy < 0 || sy > H) { s.x = (rnd() - 0.5) * 2; s.y = (rnd() - 0.5) * 2; s.z = 1.2; s.px = null; continue; }
          if (s.px !== null) { const c = 1 - s.z / 1.25; ctx.strokeStyle = `rgba(${170 + c * 80},${200 + c * 50},255,${0.25 + c * 0.75})`; ctx.lineWidth = 0.4 + c * 1.6; ctx.beginPath(); ctx.moveTo(s.px, s.py); ctx.lineTo(sx, sy); ctx.stroke(); }
          s.px = sx; s.py = sy;
        }
      } });
  }

  // 10 ----------------------------------------------------------------- Liquid Glass (drifting colour blobs)
  { const B = [['99,102,241', 0.00011, 0.00017, 0.0], ['34,211,238', 0.00015, 0.00009, 1.7], ['244,63,94', 0.00009, 0.00013, 3.1], ['168,85,247', 0.00013, 0.00012, 4.4], ['56,189,248', 0.00007, 0.00016, 5.6]];
    def({ id: 'mesh', name: 'Liquid Glass', desc: 'Soft colour blobs melting into each other', acc: '150,140,255', base: '#07080d', swatch: ['#07080d', '#4f46e5', '#22d3ee'],
      init() {},
      draw(now) {
        fillBase('#07080d'); ctx.globalCompositeOperation = 'lighter';
        B.forEach(([rgb, sx, sy, ph], i) => glow(W * (0.5 + 0.42 * Math.sin(now * sx + ph)), H * (0.5 + 0.4 * Math.cos(now * sy + ph * 1.3)), W * (0.3 + 0.06 * Math.sin(now * 0.0004 + i)), rgb, 0.34));
        const a = now * 0.00012, g = ctx.createLinearGradient(W * (0.5 + Math.cos(a) * 0.6), H * (0.5 + Math.sin(a) * 0.6), W * (0.5 - Math.cos(a) * 0.6), H * (0.5 - Math.sin(a) * 0.6));
        g.addColorStop(0, 'rgba(255,255,255,0)'); g.addColorStop(0.5, 'rgba(255,255,255,.05)'); g.addColorStop(1, 'rgba(255,255,255,0)'); ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
      } });
  }

  // ---------------------------------------------------------------------- engine
  let cur = list[0];
  function setTheme(id, persist) {
    cur = list.find((t) => t.id === id) || list[0];
    ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.globalAlpha = 1; ctx.globalCompositeOperation = 'source-over'; ctx.textAlign = 'start'; ctx.lineCap = 'butt';
    cur.init();
    const r = document.documentElement.style; r.setProperty('--acc', cur.acc); r.setProperty('--bgbase', cur.base);
    if (persist) { try { localStorage.setItem('pulse.theme', cur.id); } catch {} }
    return cur.id;
  }
  window.__waveResize = () => { resize(); if (cur) cur.init(); };
  window.PULSE_THEME = {
    list: list.map(({ id, name, desc, acc, swatch }) => ({ id, name, desc, acc, swatch })),
    set: setTheme, current: () => cur.id,
  };
  let saved = null; try { saved = localStorage.getItem('pulse.theme'); } catch {}
  setTheme(saved);

  let last = 0;
  function frame(now) {
    requestAnimationFrame(frame);
    if (document.hidden || now - last < 33) return; last = now;
    ctx.globalAlpha = 1; ctx.globalCompositeOperation = 'source-over'; ctx.textAlign = 'start'; ctx.lineCap = 'butt';
    try { cur.draw(now); } catch (e) { /* a theme must never take the dashboard down */ }
  }
  requestAnimationFrame(frame);
})();
