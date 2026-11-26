// Palette wallpapers: seven pieces drawn from a theme's colors.toml, so every
// theme gets the same set in its own colours. Shared by the generator
// (gen_palette_wallpapers.py renders it headless in Chromium) and by the
// proposals page. Everything is seeded, so output is reproducible.
//
// Expects a global PALETTES = { <theme>: { mode, background, foreground, accent, ... } }.
const W = 2560, H = 1440, TAU = Math.PI * 2;

// ---------------------------------------------------------------- colour
function rgb(h) { h = h.replace('#', ''); return [0, 2, 4].map(i => parseInt(h.slice(i, i + 2), 16)); }
function hex(c) { return '#' + c.map(v => Math.round(Math.max(0, Math.min(255, v))).toString(16).padStart(2, '0')).join(''); }
function mix(a, b, t) { const x = rgb(a), y = rgb(b); return hex(x.map((v, i) => v + (y[i] - v) * t)); }
function alpha(h, a) { const [r, g, b] = rgb(h); return `rgba(${r},${g},${b},${a})`; }
function lum(h) { const [r, g, b] = rgb(h); return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255; }
function dist(a, b) { const x = rgb(a), y = rgb(b); return Math.hypot(x[0] - y[0], x[1] - y[1], x[2] - y[2]); }

function palette(name) {
  const p = PALETTES[name];
  const dark = p.mode !== 'light';
  const bg = p.background, fg = p.foreground, accent = p.accent;
  // Spot colours: the accent first, then the theme's hues that stand apart from it and the ground.
  const hues = [];
  for (const k of ['accent', 'cyan', 'magenta', 'blue', 'yellow', 'green', 'red', 'orange']) {
    const c = p[k];
    if (c && hues.every(h => dist(h, c) > 60) && dist(c, bg) > 90) hues.push(c);
  }
  while (hues.length < 3) hues.push(mix(accent, fg, hues.length * 0.35));
  return {
    name, dark, bg, fg, accent, hues,
    deep: p.dark_background || mix(bg, '#000000', 0.3),
    muted: p.muted || mix(bg, fg, 0.4),
    faint: mix(bg, fg, dark ? 0.11 : 0.13),
    dim: mix(bg, fg, dark ? 0.26 : 0.3),
  };
}

// ---------------------------------------------------------------- random + noise
function rng(seed) { let a = seed >>> 0; return () => { a |= 0; a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
function noise(seed) {
  const r = rng(seed), p = new Uint8Array(512), perm = [...Array(256).keys()];
  for (let i = 255; i > 0; i--) { const j = Math.floor(r() * (i + 1)); [perm[i], perm[j]] = [perm[j], perm[i]]; }
  for (let i = 0; i < 512; i++) p[i] = perm[i & 255];
  const G = [[1, 1], [-1, 1], [1, -1], [-1, -1], [1, 0], [-1, 0], [0, 1], [0, -1]];
  const fade = t => t * t * t * (t * (t * 6 - 15) + 10);
  const n2 = (x, y) => {
    const X = Math.floor(x), Y = Math.floor(y), xf = x - X, yf = y - Y, xi = X & 255, yi = Y & 255;
    const g = (h, dx, dy) => { const v = G[h & 7]; return v[0] * dx + v[1] * dy; };
    const u = fade(xf), v = fade(yf);
    const a = g(p[p[xi] + yi], xf, yf), b = g(p[p[xi + 1] + yi], xf - 1, yf);
    const c = g(p[p[xi] + yi + 1], xf, yf - 1), d = g(p[p[xi + 1] + yi + 1], xf - 1, yf - 1);
    return (a + (b - a) * u) + ((c + (d - c) * u) - (a + (b - a) * u)) * v;
  };
  n2.fbm = (x, y, oct = 4) => { let s = 0, amp = 0.5, f = 1; for (let i = 0; i < oct; i++) { s += amp * n2(x * f, y * f); f *= 2; amp *= 0.5; } return s; };
  return n2;
}

// Line width in wallpaper pixels, never thinner than ~0.7 screen px on a small preview.
let Q = 1;
const lw = w => Math.max(w, 0.7 / Q);

function vignette(ctx, P, strength) {
  const g = ctx.createRadialGradient(W / 2, H / 2, H * 0.35, W / 2, H / 2, W * 0.7);
  g.addColorStop(0, alpha(P.deep, 0)); g.addColorStop(1, alpha(P.dark ? P.deep : mix(P.bg, P.fg, 0.25), strength));
  ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
}
function label(ctx, text, x, y, color, size = 18, align = 'left', spacing = 4) {
  ctx.font = `700 ${size}px "JetBrains Mono", "JetBrainsMono Nerd Font", monospace`; ctx.fillStyle = color; ctx.textAlign = align; ctx.textBaseline = 'middle';
  if ('letterSpacing' in ctx) ctx.letterSpacing = spacing + 'px';
  ctx.fillText(text, x, y);
  if ('letterSpacing' in ctx) ctx.letterSpacing = '0px';
}

// ---------------------------------------------------------------- the concepts
const CONCEPTS = [
{
  slug: 'survey', name: 'Survey',
  desc: 'A topographic sheet: contour lines traced over a seeded landscape, every fifth one an accented index line, with spot heights and a small map legend in the corner.',
  draw(ctx, P) {
    const n = noise(71), R = rng(7);
    ctx.fillStyle = P.bg; ctx.fillRect(0, 0, W, H);
    const step = Math.max(8, 10 / Math.min(1, Q * 1.6)), cols = Math.ceil(W / step) + 1, rows = Math.ceil(H / step) + 1;
    const f = new Float32Array(cols * rows); let lo = 1e9, hi = -1e9;
    for (let j = 0; j < rows; j++) for (let i = 0; i < cols; i++) {
      const x = i * step, y = j * step;
      const v = n.fbm(x / 900, y / 900, 5) + 0.35 * Math.exp(-((x - W * 0.63) ** 2 + (y - H * 0.42) ** 2) / (2 * 380 ** 2));
      f[j * cols + i] = v; if (v < lo) lo = v; if (v > hi) hi = v;
    }
    const levels = 30;
    for (let L = 1; L < levels; L++) {
      const t = lo + (hi - lo) * L / levels, index = L % 5 === 0;
      ctx.beginPath();
      for (let j = 0; j < rows - 1; j++) for (let i = 0; i < cols - 1; i++) {
        const a = f[j * cols + i], b = f[j * cols + i + 1], c = f[(j + 1) * cols + i + 1], d = f[(j + 1) * cols + i];
        const k = (a > t) | (b > t) << 1 | (c > t) << 2 | (d > t) << 3;
        if (k === 0 || k === 15) continue;
        const x = i * step, y = j * step, e = [];
        const lerp = (p, q) => (t - p) / (q - p);
        if ((a > t) !== (b > t)) e.push([x + step * lerp(a, b), y]);
        if ((b > t) !== (c > t)) e.push([x + step, y + step * lerp(b, c)]);
        if ((d > t) !== (c > t)) e.push([x + step * lerp(d, c), y + step]);
        if ((a > t) !== (d > t)) e.push([x, y + step * lerp(a, d)]);
        for (let s = 0; s + 1 < e.length; s += 2) { ctx.moveTo(e[s][0], e[s][1]); ctx.lineTo(e[s + 1][0], e[s + 1][1]); }
      }
      ctx.strokeStyle = index ? alpha(P.accent, 0.75) : P.faint;
      ctx.lineWidth = lw(index ? 2.4 : 1.3); ctx.stroke();
    }
    // spot heights
    for (let s = 0; s < 6; s++) {
      const x = 200 + R() * (W - 400), y = 160 + R() * (H - 320);
      ctx.strokeStyle = P.dim; ctx.lineWidth = lw(2);
      ctx.beginPath(); ctx.moveTo(x - 12, y); ctx.lineTo(x + 12, y); ctx.moveTo(x, y - 12); ctx.lineTo(x, y + 12); ctx.stroke();
      label(ctx, String(Math.round(400 + R() * 1400)), x + 20, y - 16, P.dim, 17, 'left', 2);
    }
    // legend
    const lx = W - 470, ly = H - 170;
    ctx.fillStyle = alpha(P.bg, 0.85); ctx.fillRect(lx, ly, 400, 110);
    ctx.strokeStyle = P.dim; ctx.lineWidth = lw(1.5); ctx.strokeRect(lx, ly, 400, 110);
    label(ctx, 'SHEET 07 · ' + P.name.toUpperCase(), lx + 22, ly + 34, P.fg, 18);
    label(ctx, 'CONTOUR 20 M · 1:25 000', lx + 22, ly + 72, P.dim, 15);
    ctx.fillStyle = P.accent; ctx.fillRect(lx + 300, ly + 66, 30, 6); ctx.fillStyle = P.dim; ctx.fillRect(lx + 330, ly + 66, 30, 6);
  },
},
{
  slug: 'horizon', name: 'Horizon',
  desc: 'Mountain ranges receding into haze under a banded setting sun. Far ridges take the accent, near ones fall to the ground colour; dark themes get a star field.',
  draw(ctx, P) {
    const n = noise(12), R = rng(12);
    const sky = ctx.createLinearGradient(0, 0, 0, H);
    sky.addColorStop(0, P.dark ? P.deep : P.bg); sky.addColorStop(0.62, mix(P.bg, P.accent, P.dark ? 0.2 : 0.16)); sky.addColorStop(1, P.bg);
    ctx.fillStyle = sky; ctx.fillRect(0, 0, W, H);
    if (P.dark) for (let i = 0; i < 420; i++) {
      const x = R() * W, y = R() * H * 0.55, m = R() ** 3;
      ctx.fillStyle = alpha(P.fg, 0.25 + 0.6 * m); ctx.beginPath(); ctx.arc(x, y, 0.8 + 2.2 * m, 0, TAU); ctx.fill();
    }
    // the sun, cut into bands toward its base
    const sx = W * 0.64, sy = H * 0.4, sr = 300;
    ctx.save(); ctx.beginPath(); ctx.rect(0, 0, W, sy - sr * 0.1);
    for (let k = 0, y = sy - sr * 0.1; y < sy + sr; k++) { const gap = 5 + k * 4, band = 30 - k * 3; ctx.rect(0, y + gap, W, Math.max(6, band)); y += gap + Math.max(6, band); }
    ctx.clip();
    const sg = ctx.createLinearGradient(0, sy - sr, 0, sy + sr);
    sg.addColorStop(0, mix(P.accent, P.fg, P.dark ? 0.35 : 0)); sg.addColorStop(1, P.hues[1] || P.accent);
    ctx.fillStyle = sg; ctx.beginPath(); ctx.arc(sx, sy, sr, 0, TAU); ctx.fill(); ctx.restore();
    const layers = 7, far = mix(P.bg, P.accent, P.dark ? 0.38 : 0.3), near = P.dark ? P.deep : mix(P.bg, P.fg, 0.72);
    for (let i = 0; i < layers; i++) {
      const t = i / (layers - 1), base = H * (0.6 + 0.062 * i), amp = 200 * (1 - t * 0.5), fr = 1 / (700 - i * 40);
      ctx.beginPath(); ctx.moveTo(0, H);
      for (let x = 0; x <= W; x += 8) {
        const r = 1 - Math.abs(n(x * fr + i * 37.1, i * 9.7)), y = base - amp * (0.55 * r * r + 0.45 * (n.fbm(x * fr * 2.3, i * 3.3, 3) + 0.5));
        ctx.lineTo(x, y);
      }
      ctx.lineTo(W, H); ctx.closePath();
      ctx.fillStyle = mix(far, near, Math.pow(t, 0.85)); ctx.fill();
    }
  },
},
{
  slug: 'current', name: 'Current',
  desc: 'A flow field: a few thousand streamlines following a seeded current, each coloured by the region it starts in, so the theme’s hues pool into slow-moving bands.',
  draw(ctx, P) {
    const n = noise(33), band = noise(34), R = rng(33);
    ctx.fillStyle = P.bg; ctx.fillRect(0, 0, W, H);
    const lines = Math.round(3200 * Math.max(0.35, Math.min(1, Q * 1.4)));
    const cols = [P.hues[0], P.hues[1], P.hues[2], P.dim];
    ctx.lineCap = 'round';
    for (let l = 0; l < lines; l++) {
      let x = R() * (W + 200) - 100, y = R() * (H + 200) - 100;
      const b = band.fbm(x / 1400, y / 1400, 2) + 0.5, c = cols[Math.min(3, Math.max(0, Math.floor(b * 4.2 - 0.3)))];
      ctx.beginPath(); ctx.moveTo(x, y);
      for (let s = 0; s < 80; s++) {
        const a = n.fbm(x / 1100, y / 1100, 3) * TAU * 1.6 + 0.4;
        x += Math.cos(a) * 7; y += Math.sin(a) * 7; ctx.lineTo(x, y);
      }
      ctx.strokeStyle = alpha(c, c === P.dim ? 0.5 : 0.42 + R() * 0.3); ctx.lineWidth = lw(1.2 + R() * 1.6); ctx.stroke();
    }
    vignette(ctx, P, P.dark ? 0.55 : 0.12);
  },
},
{
  slug: 'tiles', name: 'Tiles',
  desc: 'Truchet tiles: quarter-circle arcs on a square grid, each tile turned at random so the arcs knot into one endless maze. The accent floods in where the field rises.',
  draw(ctx, P) {
    const n = noise(48), R = rng(48), s = 96;
    ctx.fillStyle = P.bg; ctx.fillRect(0, 0, W, H);
    ctx.lineCap = 'butt';
    for (let y = 0; y < H + s; y += s) for (let x = 0; x < W + s; x += s) {
      const v = n.fbm((x + s / 2) / 1300, (y + s / 2) / 1300, 3);
      const c = v > 0.2 ? P.accent : v > 0.08 ? mix(P.faint, P.accent, 0.5) : P.faint;
      ctx.strokeStyle = c; ctx.lineWidth = lw(s * 0.13);
      ctx.beginPath();
      if (R() < 0.5) { ctx.arc(x, y, s / 2, 0, Math.PI / 2); ctx.moveTo(x + s, y + s / 2); ctx.arc(x + s, y + s, s / 2, -Math.PI / 2, Math.PI, true); }
      else { ctx.arc(x + s, y, s / 2, Math.PI / 2, Math.PI); ctx.moveTo(x + s / 2, y + s); ctx.arc(x, y + s, s / 2, 0, -Math.PI / 2, true); }
      ctx.stroke();
      ctx.fillStyle = P.dim; ctx.fillRect(x - 2, y - 2, 4, 4);
    }
    vignette(ctx, P, P.dark ? 0.6 : 0.15);
  },
},
{
  slug: 'celestial', name: 'Celestial',
  desc: 'A star chart: a curved coordinate grid, a dashed ecliptic, a few thousand stars by magnitude, and six invented constellations traced and named in the accent.',
  draw(ctx, P) {
    const R = rng(91);
    ctx.fillStyle = P.dark ? P.deep : P.bg; ctx.fillRect(0, 0, W, H);
    const cx = W * 0.42, cy = H * 2.1;
    ctx.strokeStyle = P.faint; ctx.lineWidth = lw(1.2);
    for (let r = 900; r < 4200; r += 190) { ctx.beginPath(); ctx.arc(cx, cy, r, 0, TAU); ctx.stroke(); }
    for (let a = -100; a <= -80 + 360; a += 6) { const t = a * Math.PI / 180; ctx.beginPath(); ctx.moveTo(cx + Math.cos(t) * 900, cy + Math.sin(t) * 900); ctx.lineTo(cx + Math.cos(t) * 4200, cy + Math.sin(t) * 4200); ctx.stroke(); }
    ctx.setLineDash([18, 14]); ctx.strokeStyle = alpha(P.accent, 0.45); ctx.lineWidth = lw(2);
    ctx.beginPath(); ctx.ellipse(W * 0.5, H * 0.95, W * 0.75, H * 0.7, -0.08, Math.PI * 1.02, Math.PI * 1.98); ctx.stroke(); ctx.setLineDash([]);
    for (let i = 0; i < 2600; i++) {
      const x = R() * W, y = R() * H, m = R() ** 4, tint = R() < 0.06;
      ctx.fillStyle = alpha(tint ? P.hues[1] : P.fg, 0.25 + 0.7 * m); ctx.beginPath(); ctx.arc(x, y, 0.7 + 3 * m, 0, TAU); ctx.fill();
    }
    const names = ['THE LANTERN', 'OSPREY', 'ANVIL', 'HALCYON', 'THE KITE', 'FERRA'];
    const spots = [[0.14, 0.24], [0.42, 0.18], [0.74, 0.22], [0.2, 0.68], [0.56, 0.58], [0.84, 0.7]];
    spots.forEach(([fx, fy], k) => {
      let x = fx * W, y = fy * H, a = R() * TAU; const pts = [[x, y]];
      for (let i = 0; i < 5 + Math.floor(R() * 3); i++) { a += (R() - 0.5) * 2.2; const d = 70 + R() * 110; x += Math.cos(a) * d; y += Math.sin(a) * d * 0.8; pts.push([x, y]); }
      ctx.strokeStyle = alpha(P.accent, 0.8); ctx.lineWidth = lw(1.8);
      ctx.beginPath(); pts.forEach(([px, py], i) => i ? ctx.lineTo(px, py) : ctx.moveTo(px, py)); ctx.stroke();
      pts.forEach(([px, py]) => {
        ctx.fillStyle = alpha(P.accent, 0.18); ctx.beginPath(); ctx.arc(px, py, 14, 0, TAU); ctx.fill();
        ctx.fillStyle = P.dark ? P.fg : P.accent; ctx.beginPath(); ctx.arc(px, py, 4.5, 0, TAU); ctx.fill();
      });
      const top = pts.reduce((m, p) => p[1] < m[1] ? p : m);
      label(ctx, names[k], top[0], top[1] - 36, P.accent, 18, 'center', 6);
    });
    label(ctx, 'EPOCH 2026.9 · NORTHERN SKY', W - 90, H - 80, P.dim, 16, 'right', 4);
  },
},
{
  slug: 'orrery', name: 'Orrery',
  desc: 'A drafted solar system: a glowing sun, tilted elliptical orbits, planets in the theme’s hues (one ringed), a comet, and a degree scale around the outer orbit.',
  draw(ctx, P) {
    const R = rng(5);
    ctx.fillStyle = P.bg; ctx.fillRect(0, 0, W, H);
    const cx = W * 0.4, cy = H * 0.52, tilt = -0.2, k = 0.42;
    ctx.save(); ctx.translate(cx, cy); ctx.rotate(tilt);
    const orbits = [170, 290, 420, 570, 740, 930, 1140, 1370];
    orbits.forEach((r, i) => {
      ctx.setLineDash(i % 3 === 2 ? [10, 12] : []); ctx.strokeStyle = i === 3 ? alpha(P.accent, 0.6) : P.faint; ctx.lineWidth = lw(i === 3 ? 2 : 1.4);
      ctx.beginPath(); ctx.ellipse(0, 0, r, r * k, 0, 0, TAU); ctx.stroke();
    });
    ctx.setLineDash([]);
    const outer = orbits[orbits.length - 1] + 70;
    for (let d = 0; d < 360; d += 2) {
      const t = d * Math.PI / 180, long = d % 10 === 0, r1 = outer, r2 = outer + (long ? 34 : 14);
      ctx.strokeStyle = long ? P.dim : P.faint; ctx.lineWidth = lw(long ? 2 : 1.2);
      ctx.beginPath(); ctx.moveTo(Math.cos(t) * r1, Math.sin(t) * r1 * k); ctx.lineTo(Math.cos(t) * r2, Math.sin(t) * r2 * k); ctx.stroke();
    }
    // a sightline from the sun to the fourth planet, with its angle
    const a4 = -0.9;
    ctx.strokeStyle = alpha(P.accent, 0.55); ctx.lineWidth = lw(1.5);
    ctx.beginPath(); ctx.moveTo(0, 0); ctx.lineTo(Math.cos(a4) * orbits[3], Math.sin(a4) * orbits[3] * k); ctx.stroke();
    ctx.beginPath(); ctx.ellipse(0, 0, 120, 120 * k, 0, a4, 0); ctx.stroke();
    orbits.forEach((r, i) => {
      const a = i === 3 ? a4 : R() * TAU, x = Math.cos(a) * r, y = Math.sin(a) * r * k, pr = [8, 11, 14, 18, 12, 30, 24, 16][i];
      const c = P.hues[i % P.hues.length];
      ctx.fillStyle = P.bg; ctx.beginPath(); ctx.arc(x, y, pr + 6, 0, TAU); ctx.fill();
      ctx.fillStyle = c; ctx.beginPath(); ctx.arc(x, y, pr, 0, TAU); ctx.fill();
      if (i === 5) { ctx.strokeStyle = P.fg; ctx.lineWidth = lw(3); ctx.beginPath(); ctx.ellipse(x, y, pr * 2, pr * 0.55, 0.35, 0, TAU); ctx.stroke(); }
    });
    ctx.restore();
    const glow = ctx.createRadialGradient(cx, cy, 0, cx, cy, 200);
    glow.addColorStop(0, alpha(P.accent, 0.55)); glow.addColorStop(1, alpha(P.accent, 0));
    ctx.fillStyle = glow; ctx.beginPath(); ctx.arc(cx, cy, 200, 0, TAU); ctx.fill();
    ctx.fillStyle = P.accent; ctx.beginPath(); ctx.arc(cx, cy, 50, 0, TAU); ctx.fill();
    label(ctx, 'θ 47.2°', cx + 150, cy - 70, P.accent, 18, 'left', 2);
    // comet
    const hx = W * 0.8, hy = H * 0.22, tg = ctx.createLinearGradient(hx, hy, hx + 520, hy - 180);
    tg.addColorStop(0, alpha(P.fg, 0.7)); tg.addColorStop(1, alpha(P.fg, 0));
    ctx.fillStyle = tg; ctx.beginPath(); ctx.moveTo(hx, hy - 7); ctx.lineTo(hx + 520, hy - 200); ctx.lineTo(hx + 540, hy - 150); ctx.lineTo(hx, hy + 7); ctx.fill();
    ctx.fillStyle = P.fg; ctx.beginPath(); ctx.arc(hx, hy, 8, 0, TAU); ctx.fill();
    label(ctx, 'PLATE IV · THE INNER COURTS', W - 90, H - 80, P.dim, 16, 'right', 4);
  },
},
{
  slug: 'dither', name: 'Dither',
  desc: 'Pixel art without pixels to push: a glow rising from below the horizon, rendered as an 8×8 Bayer-dithered gradient in three tones of the theme. Crisp at any scale.',
  draw(ctx, P) {
    const n = noise(64), px = Q < 0.4 ? 16 : 10, M = [0, 32, 8, 40, 2, 34, 10, 42, 48, 16, 56, 24, 50, 18, 58, 26, 12, 44, 4, 36, 14, 46, 6, 38, 60, 28, 52, 20, 62, 30, 54, 22, 3, 35, 11, 43, 1, 33, 9, 41, 51, 19, 59, 27, 49, 17, 57, 25, 15, 47, 7, 39, 13, 45, 5, 37, 63, 31, 55, 23, 61, 29, 53, 21];
    ctx.fillStyle = P.bg; ctx.fillRect(0, 0, W, H);
    const mid = mix(P.bg, P.accent, 0.42), hot = P.accent, gx = W * 0.5, gy = H * 0.86;
    for (let j = 0; j * px < H; j++) for (let i = 0; i * px < W; i++) {
      const x = i * px + px / 2, y = j * px + px / 2;
      const d = Math.hypot((x - gx) / 1.7, y - gy) / 900;
      let v = Math.max(0, 1 - d) ** 1.6; if (v > 0.05) v += 0.06 * n(x / 300, y / 300);
      if (y > gy) v *= Math.max(0, 1 - (y - gy) / 140);
      const th = (M[(j & 7) * 8 + (i & 7)] + 0.5) / 64;
      const c = v * 2 > 1 + th ? hot : v * 2 > th ? mid : null;
      if (c) { ctx.fillStyle = c; ctx.fillRect(i * px, j * px, px, px); }
    }
    ctx.fillStyle = P.dark ? P.deep : mix(P.bg, P.fg, 0.08); ctx.fillRect(0, gy, W, H - gy);
    ctx.fillStyle = P.accent; ctx.fillRect(0, gy, W, px);
    for (let k = 1; k < 8; k++) { const y = gy + px + (k * k) * 9; ctx.fillStyle = alpha(P.accent, 0.5 - k * 0.05); ctx.fillRect(0, y, W, Math.max(2, px / 3)); }
  },
},
];

