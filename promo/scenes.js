// Every frame is a pure function of time: seek(t) draws the frame at t.
// Real screens come from clips/ (filmed in the iOS Simulator); render.mjs
// unpacks them into .frames/ first.
const S = TL.scenes, stage = document.querySelector('#stage');
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x)), mix = (a, b, x) => a + (b - a) * x;
const out = x => 1 - (1 - x) ** 4, inn = x => x ** 3, lin = x => x;
const inout = x => (x < .5 ? 8 * x ** 4 : 1 - (-2 * x + 2) ** 4 / 2);
/** 0 → 1 between a and b. */
const k = (t, a, b, e = out) => e(clamp((t - a) / (b - a)));
/** 1 between a and b, easing in over i and out over o seconds. */
const during = (t, a, b, i = .4, o = .3) => k(t, a, a + i) * (1 - k(t, b - o, b, inn));
/** Lands at 1 with a small, damped overshoot. */
const spring = (t, t0, w = 13, d = 10) => (t <= t0 ? 0 : 1 - Math.exp(-d * (t - t0)) * Math.cos(w * (t - t0)));
/** Keyframes [[time, value], …], eased between neighbours. */
const kf = (t, f, e = inout) => {
  if (t <= f[0][0]) return f[0][1];
  for (let i = 1; i < f.length; i++) if (t < f[i][0]) return mix(f[i - 1][1], f[i][1], e((t - f[i - 1][0]) / (f[i][0] - f[i - 1][0])));
  return f.at(-1)[1];
};
const lerp = (a, b, x) => a.map((v, i) => mix(v, b[i], x));
const rgb = (a, b, x) => `rgb(${lerp(a, b, x).map(Math.round)})`;
const C = { ground: [6, 2, 3], deep: [139, 0, 0], accent: [255, 77, 77], green: [48, 209, 88], purple: [199, 125, 255], blue: [51, 140, 237], card: [28, 28, 30], white: [255, 255, 255], black: [0, 0, 0], day: [31, 57, 38] };
const clock = s => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`;

// ---------- Building blocks ----------
const el = (cls = '', html = '', parent = stage) => { const d = document.createElement('div'); d.className = cls; d.innerHTML = html; parent.append(d); return d; };
const css = (e, o) => { for (const p in o) e.style[p] = o[p]; };
const show = (e, v) => { e.style.visibility = v ? 'visible' : 'hidden'; return v; };
const text = (e, v) => { if (e.textContent !== v) e.textContent = v; };
/** A plain rectangle: [x, y, w, h], radius, colour. */
const rect = (e, [x, y, w, h], r, color) => css(e, { transform: `translate(${x}px,${y}px)`, width: `${w}px`, height: `${h}px`, borderRadius: `${r}px`, ...(color ? { background: color } : {}) });
const at = (e, x, y, s = 1) => { e.style.transform = `translate(${x}px,${y}px) scale(${s})`; };

let waiting = [];
const image = (parent, src) => { const i = new Image(); if (src) i.src = src; parent.append(i); return i; };
/** Shows frame n of a clip; seek() waits until it is decoded. */
const frame = (img, clip, n) => {
  const src = `.frames/${clip}/${String(clamp(Math.floor(n), 0, FRAMES[clip] - 1) + 1).padStart(4, '0')}.png`;
  if (img.dataset.src !== src) { img.dataset.src = src; img.src = src; waiting.push(img.decode()); }
};
/** A piece cut out of a real screen: region [x, y, w, h] of the source. */
const piece = (region, src, r) => {
  const [x, y, w, h] = region, e = el('piece'), i = image(e, src);
  css(e, { width: `${w}px`, height: `${h}px`, borderRadius: `${r}px` }); at(i, -x, -y);
  return Object.assign(e, { region, img: i, ghost: null });
};
/** Lifts a piece from its place on a phone at (px, py, ps) to (x, y, s); a dashed outline stays behind. */
const lift = (p, ghost, amount, [px, py, ps], [x, y, s]) => {
  const [rx, ry, rw, rh] = p.region, x0 = px + rx * ps, y0 = py + ry * ps;
  at(p, mix(x0, x, amount), mix(y0, y, amount), mix(ps, s, amount));
  p.style.boxShadow = `0 ${24 * amount}px ${70 * amount}px rgba(0,0,0,${.6 * amount})`;
  if (ghost) { rect(ghost, [x0, y0, rw * ps, rh * ps], parseFloat(p.style.borderRadius) * ps); ghost.style.opacity = clamp(amount * 3); }
};
/** Words that rise out of a line and leave upwards. */
const CAPS = [];
const words = (a, b, x, y, size, lines, o = {}) => {
  const e = el('t', lines.map(l => `<span class="m"><span>${l}</span></span>`).join(''));
  css(e, { left: `${x}px`, top: `${y}px`, fontSize: `${size}px`, lineHeight: `${size * (o.lh ?? 1.08)}px`, color: o.color ?? '#fff', fontWeight: o.weight ?? 860, zIndex: o.z ?? 60, textAlign: o.align ?? 'left' });
  if (o.center) css(e, { left: '0', width: '1080px', textAlign: 'center' });
  if (o.class) e.classList.add(o.class);
  CAPS.push({ e, a, b, parts: [...e.querySelectorAll('.m > span')], step: o.step ?? .08 });
  return e;
};
const drawWords = t => CAPS.forEach(({ e, a, b, parts, step }) => {
  if (!show(e, t >= a && t < b)) return;
  parts.forEach((p, i) => { p.style.transform = `translateY(${(1 - k(t, a + i * step, a + i * step + .45)) * 112 - k(t, b - .28, b, inn) * 112}%)`; });
});

// ---------- 1–2  Hook and name: a wheel of weights ----------
const hookBg = el(); css(hookBg, { zIndex: 1 });
words(-.72, 2.95, 90, 372, 152, ['What did', 'you lift', 'last time?'], { step: .16, z: 2 });
const wheel = el('box'); css(wheel, { zIndex: 3 });
const WHEEL = ['40', '42.5', '45', '47.5', '50', '52.5', '55', '57.5', '60', '?', '60 kg'];
const wheelItems = WHEEL.map(v => { const d = el('r', v, wheel); css(d, { position: 'absolute', left: 0, fontSize: '250px', lineHeight: '330px', height: '330px', width: '100%', textAlign: 'center' }); return d; });
words(2.72, 4.45, 0, 640, 140, ['Makeitisie'], { center: 1, z: 5 });
words(3.3, 4.45, 0, 792, 140, ['remembers.'], { center: 1, z: 5, color: 'var(--accent)' });
words(3.62, 4.45, 0, 1368, 46, ['Your gym log for iPhone'], { center: 1, z: 5, weight: 560, color: 'var(--sec)' });
function hook(t) {
  if (!show(hookBg, t < 3)) wheel.style.visibility = 'hidden';
  if (!show(wheel, t < 5.1)) { wheelItems.forEach(d => show(d, false)); return; }
  rect(hookBg, [0, 0, 1080, 1920], 0, 'var(--deep)');
  const g = k(t, 2.42, 2.92, inout), [x, y, w, h] = lerp([90, 980, 870, 340], [0, 0, 1080, 1920], g);
  rect(wheel, [x, y, w, h], 48 * (1 - g), rgb(C.black, C.ground, g));
  const pos = t < 2.9 ? 9 * out(clamp((t + .25) / 1.95)) : 9 + spring(t, 3.32, 11, 9), leave = k(t, 4.35, 4.95, inout);
  wheelItems.forEach((d, i) => {
    const off = (i - pos) * 330, near = clamp(1 - Math.abs(off) / 330);
    if (!show(d, near > .01)) return;
    const s = mix(1, .2, i === 10 ? leave : 0);
    css(d, { transform: `translateY(${980 - y + 5 + off + (i === 10 ? leave * -290 : 0)}px) scale(${s})`, opacity: (i === 10 ? 1 - k(t, 4.8, 5.0, lin) : 1) * (g > .5 ? near ** 2 : 1), color: i === 9 ? 'var(--accent)' : '#fff' });
  });
}

// ---------- Barbell: a plate per chapter ----------
// Units are the app icon's: a plate pair is the icon, more plates go outside.
const PLATES = [[127, 76, 360], [220, 61, 260], [291, 52, 220], [353, 46, 184], [409, 40, 150], [459, 34, 118]];
const bar = el(); css(bar, { zIndex: 70 });
const barbell = (cx, cy, s, half, plates, fill, alpha = 1) => {
  let g = `<rect x="${-half}" y="-27" width="${2 * half}" height="55" rx="6" fill="${fill}"/>`;
  plates.forEach((p, i) => {
    if (p < .01) return;
    const [x, w, h] = PLATES[i], slide = (1 - Math.min(p, 1.08)) * 300;
    for (const X of [x + slide, -x - w - slide]) g += `<rect x="${X}" y="${-h / 2}" width="${w}" height="${h}" rx="${w * .4}" fill="${fill}" opacity="${clamp(p * 1.8)}"/>`;
  });
  bar.innerHTML = `<svg width="1080" height="1920" viewBox="0 0 1080 1920"><g transform="translate(${cx} ${cy}) scale(${s})" opacity="${alpha}">${g}</g></svg>`;
};
function drawBar(t) {
  if (t < 2.7) return barbell(0, 0, 0, 0, [], '#fff');
  if (t < S.promise + .1) {
    const small = k(t, 4.3, 4.85, inout);
    const alpha = 1 - during(t, 7.35, 9.95, .15, .3) - k(t, S.promise - .15, S.promise + .05, lin);
    const flip = t > 12.2 && t < 13.75;
    const plates = PLATES.map((_, i) => i < 2 ? spring(t, 2.78 + i * .12) * (1 - (i === 1 ? k(t, 4.3, 4.6) : 0)) + (i === 1 ? spring(t, TL.plates[1]) : 0) : spring(t, TL.plates[i]));
    return barbell(540, mix(480, 262, small), mix(.78, .3, small), mix(300, 540, small) * k(t, 2.7, 3), plates, flip ? '#04210c' : '#fff', clamp(alpha));
  }
  // Outro: the three bands close into the bar, then the plates slide on.
  const o = S.outro;
  if (t < o + .42) return barbell(0, 0, 0, 0, [], '#fff');
  barbell(540, 560, 1.02, mix(530, 250, k(t, o + .5, o + 1, inout)), PLATES.map((_, i) => i < 2 ? spring(t, o + .62 + i * .13) : 0), '#fff');
}

// ---------- 3–4  The next weight, then one tap (real screens) ----------
const P1 = .829;
const work = el('phone'); css(work, { zIndex: 10 });
const before = image(work, 'clips/before.png'), after = image(work, 'clips/after.png');
after.style.clipPath = 'inset(0 0 717px 0)';
const topPanel = el(); css(topPanel, { zIndex: 20 });
const pill = piece([96, 1002, 594, 98], 'clips/before.png', 24), pillGhost = el('ghost');
const kilo = piece([432, 1390, 342, 112], 'clips/before.png', 24), kiloGhost = el('ghost');
const rest = piece([36, 1907, 1134, 442], 'clips/after.png', 60);
[pill, kilo].forEach(e => css(e, { zIndex: 26 })); [pillGhost, kiloGhost].forEach(e => css(e, { zIndex: 25 })); css(rest, { zIndex: 12 });
const redPanel = el(); css(redPanel, { zIndex: 30 });
words(4.72, 5.72, 90, 372, 96, ['Your next weight,', 'filled in.']);
words(5.68, 7.42, 90, 372, 96, ['Tells you when', 'to <span style="color:var(--green)">go up.</span>']);
words(7.62, 8.36, 90, 1286, 128, ['Did the set?']);
words(8.36, 9.62, 90, 1262, 168, ['One tap.']);
function weight(t) {
  const on = t > 4.3 && t < 9.95;
  [work, topPanel, pill, kilo, pillGhost, kiloGhost, rest].forEach(e => show(e, on));
  if (!on) return;
  const y = kf(t, [[4.32, 1960], [4.98, -60]], out) + (t > 7.35 ? (-700 + 60) * k(t, 7.38, 7.9, inout) : 0), ph = [40, y, P1];
  at(work, ...ph);
  rect(topPanel, [0, mix(0, -700, k(t, 7.38, 7.8, inout)), 1080, 640], 0, 'var(--ground)');
  const tapped = TL.taps[0];
  after.style.opacity = k(t, tapped + .02, tapped + .14, lin);
  before.style.filter = `brightness(${1 - .12 * during(t, tapped - .06, tapped + .1, .05, .05)})`;
  const a = during(t, 5.02, 5.72, .3, .25), b = during(t, 5.7, 7.42, .42, .3);
  show(kilo, a > .001); show(kiloGhost, a > .001); show(pill, b > .001); show(pillGhost, b > .001);
  lift(kilo, kiloGhost, a, ph, [540 - 171 * 2.5, 990, 2.5]);
  css(kilo, { background: 'var(--card)' });
  lift(pill, pillGhost, b, ph, [540 - 297 * 1.44, 930, 1.44]);
  if (show(rest, t > tapped)) { const r = spring(t, tapped + .06, 9, 11); at(rest, 40 + 36 * P1, y + 1907 * P1 + (1 - r) * 420, P1); }
}

// ---------- 5  Rest: the panel drains, then turns green ----------
const TURN = 12.2; // on the word "green"
const level = el(); css(level, { zIndex: 31 });
const restLabel = el('t', 'RECOVERING'), restClock = el('r');
css(restLabel, { zIndex: 41, fontSize: '46px', letterSpacing: '.04em', width: '1080px', textAlign: 'center' }); css(restClock, { zIndex: 41, fontSize: '430px', lineHeight: '430px', width: '1080px', textAlign: 'center' });
const greenBar = piece([0, 0, 1134, 442], null, 60); css(greenBar, { zIndex: 42 }); at(greenBar.img, 0, 0);
words(9.95, 11.72, 90, 372, 104, ['Rest starts', 'by itself.']);
words(11.76, 13.78, 90, 372, 104, ['Green means', 'good to go.'], { class: 'onGreen' });
function resting(t) {
  const y = kf(t, [[7.34, 1920], [7.72, 1236], [9.38, 1236], [9.88, 0]], inout);
  if (show(redPanel, t > 7.3 && t < 14.35)) {
    const shrink = k(t, 13.72, 14.22, inout), green = k(t, TURN, TURN + .16, lin), r = lerp([0, y, 1080, 1920 - y], [LOCK[0], LOCK[1], 1206 * LOCK[2], 2622 * LOCK[2]], shrink);
    const base = t < TURN ? rgb([42, 0, 0], [42, 0, 0], 0) : rgb(C.green, C.black, k(t, 13.8, 14.2, lin));
    rect(redPanel, r, 172 * LOCK[2] * shrink, t < 9.9 ? 'var(--deep)' : base);
    redPanel.style.opacity = 1 - k(t, 14.2, 14.34, lin);
    // What's left of the rest, as a level that falls.
    const full = 1 - (180 - secondsLeft(t)) / 180, top = 1920 * (1 - full);
    show(level, t > 9.88 && t < TURN + .18);
    rect(level, [0, mix(top, 0, green), 1080, 1920], 0, rgb(C.deep, C.green, green));
  } else show(level, false);
  const on = t > 9.8 && t < 13.85, a = k(t, 9.75, 10.2) * (1 - k(t, 13.6, 13.85, lin)), dark = t > TURN + .06;
  [restLabel, restClock, greenBar].forEach(e => show(e, on));
  if (!on) return;
  text(restClock, clock(Math.ceil(secondsLeft(t) - .001))); 
  const pop = 1 + .06 * Math.exp(-9 * Math.max(0, t - TURN)) * (t > TURN);
  css(restClock, { transform: `translate(${540 - 540 * pop}px,${mix(970, 700, k(t, 9.75, 10.25)) + 215 - 215 * pop}px) scale(${pop})`, opacity: a, color: dark ? '#04210c' : '#fff' });
  css(restLabel, { transform: `translate(0,${mix(920, 650, k(t, 9.8, 10.3))}px)`, opacity: a * (1 - k(t, TURN, TURN + .1, lin)), color: dark ? '#04210c' : '#fff' });
  document.querySelector('.onGreen').style.color = dark ? '#04210c' : '#fff';
  const up = spring(t, TURN + .2, 9, 10);
  if (show(greenBar, t > TURN + .2)) { frame(greenBar.img, 'green', 37 + (t - TURN) * 30); at(greenBar, 540 - 567 * .82, mix(1960, 1186, up) + k(t, 13.6, 13.95, inn) * 900, .82); greenBar.style.boxShadow = '0 20px 60px rgba(0,40,10,.35)'; }
}
/** The clock runs fast to one minute left, where the app turns green, then at its real speed. */
const secondsLeft = t => (t < TURN ? kf(t, [[10.1, 180], [TURN, 60]], x => mix(x, x * x * (3 - 2 * x), .6)) : 60 - (t - TURN));

// ---------- 6  Lock Screen (real) ----------
const LOCK = [260, 650, .464];
const lock = el('phone'); css(lock, { zIndex: 9 }); const lockImg = image(lock); lockImg.style.width = '1206px';
const la = piece([42, 1764, 1122, 470], null, 78); css(la, { zIndex: 35 }); at(la.img, 0, 0); const laGhost = el('ghost'); css(laGhost, { zIndex: 34 });
words(14.35, 16.95, 90, 372, 104, ['Even on your', 'Lock Screen.']);
function lockScreen(t) {
  const on = t > 14.1 && t < 17.45;
  [lock, la, laGhost].forEach(e => show(e, on));
  if (!on) return;
  const n = (t - 14.05) * 30, y = LOCK[1] + k(t, 16.85, 17.3, inn) * 1400;
  frame(lockImg, 'lock', n); at(lock, LOCK[0], y, LOCK[2]);
  const a = k(t, 15.15, 15.65, inout);
  if (!show(la, a > 0)) { show(laGhost, false); return; }
  frame(la.img, 'activity', n);
  lift(la, laGhost, a, [LOCK[0], y, LOCK[2]], [60, 900, .855]);
  la.style.opacity = 1 - k(t, 16.95, 17.1, lin);
}

// ---------- 7  Duo: two halves, one turn ----------
const [you, alex] = ['You', 'Alex'].map((name, i) => {
  const e = el('box', `<div class="t n">${name}</div><div class="t w">${i ? '50 kg × 8' : '62.5 kg × 6'}</div><div class="t b">${i ? 'Swap to you' : 'Swap to Alex'}</div><div class="t q">Turn</div>`);
  css(e, { zIndex: 33 + i, color: i ? '#12041f' : '#fff' });
  const part = c => { const d = e.querySelector(c); css(d, { position: 'absolute', left: '52px', transformOrigin: '0 0' }); return d; };
  const p = { e, n: part('.n'), w: part('.w'), b: part('.b'), q: part('.q') };
  css(p.n, { fontSize: '190px', lineHeight: '200px' }); css(p.w, { fontSize: '66px', fontWeight: 700 }); css(p.q, { fontSize: '40px', fontWeight: 700, opacity: .75, textTransform: 'uppercase', letterSpacing: '.04em' });
  css(p.b, { fontSize: '50px', lineHeight: '120px', width: '500px', textAlign: 'center', borderRadius: '30px', fontWeight: 700, background: i ? 'var(--deep)' : 'var(--purple)', color: i ? '#fff' : '#12041f' });
  return p;
});
words(17.42, 18.6, 90, 372, 104, ['Training with', 'a friend?']);
words(18.62, 21.32, 90, 372, 104, ['Duo mode knows', 'whose turn it is.']);
function duo(t) {
  const on = t > 16.95 && t < 21.95;
  [you, alex].forEach(p => show(p.e, on));
  if (!on) return;
  const open = k(t, 17, 17.5, inout), all = k(t, 21.28, 21.52, inout), close = k(t, 21.46, 21.88, inout), tp = TL.taps;
  const turn = kf(t, [[17.5, 0], [tp[1] + .04, 0], [tp[1] + .4, 1], [tp[2] + .04, 1], [tp[2] + .4, 0], [tp[3] + .04, 0], [tp[3] + .4, 1]]); // 0 = you, 1 = Alex
  const w = mix(740, 340, turn) * (1 - all), top = 668 * (1 - all);
  const from = [[60, 900, 480, 402], [540, 900, 480, 402]], to = [[0, top, w, 1920 - top], [w, top, 1080 - w, 1920 - top]], ring = [RING[0] - RING[2], RING[1] - RING[2], 2 * RING[2], 2 * RING[2]];
  [you, alex].forEach((p, i) => {
    const act = i ? turn : 1 - turn, col = i ? C.purple : C.deep;
    if (!i && all >= 1) return show(p.e, false);
    const r = lerp(lerp(from[i], to[i], open), ring, i ? close : 0);
    const c = lerp(lerp([11, 9, 10], col, open), C.card, close);
    rect(p.e, r, mix(mix(60, 0, open), RING[2], close), `rgb(${c.map(Math.round)})`);
    const a = k(t, 17.3, 17.6, lin) * (1 - k(t, 21.24, 21.36, lin)), big = clamp((act - .15) / .85);
    css(p.n, { top: `${mix(250, 150, big)}px`, transform: `scale(${mix(.5, 1, big)})`, opacity: a * mix(.75, 1, act) });
    css(p.q, { top: '92px', opacity: .8 * a * big }); css(p.w, { top: '376px', opacity: a * big });
    const press = 1 - .05 * tp.slice(1, 4).reduce((s, x) => s + during(t, x - .06, x + .12, .05, .08), 0);
    css(p.b, { top: '562px', opacity: a * big, transform: `scale(${press})` });
  });
}

// ---------- 8  Food: what's left, then one tap each (real screens) ----------
const RING = [540, 880, 262];
const P2 = [40, -20, .829], RING2 = [40 + 281.5 * .829, -20 + 1008 * .829, 191.5 * .829];
const eat = el('phone'); css(eat, { zIndex: 10 }); const eatImg = image(eat);
const ring = el(); css(ring, { zIndex: 36 });
const ringNum = el('r'), ringSub = el('t', 'kcal left'); [ringNum, ringSub].forEach(e => css(e, { zIndex: 37, width: '520px', textAlign: 'center' }));
css(ringNum, { fontSize: '132px', lineHeight: '136px' }); css(ringSub, { fontSize: '44px', fontWeight: 600, color: 'var(--sec)' });
const meters = [['Protein', 62, 160, '98 g to go', 24.62], ['Fat', 24, 70, '46 g left', 25.1]].map(([n, v, m, s, a]) => {
  const e = el('t', `<div style="display:flex;justify-content:space-between;font-size:52px;line-height:64px"><span>${n}</span><span style="font-weight:600;color:var(--sec)">${s}</span></div><div style="height:22px;border-radius:11px;background:#39393d;margin-top:12px"><div class="f" style="height:22px;border-radius:11px;background:var(--blue)"></div></div>`);
  css(e, { width: '760px', zIndex: 36 }); return { e, f: e.querySelector('.f'), v: v / m, a };
});
const goal = piece([478, 852, 640, 186], null, 34); css(goal, { zIndex: 45, background: 'var(--card)' }); at(goal.img, -478, -852); const goalGhost = el('ghost'); css(goalGhost, { zIndex: 44 });
words(21.8, 25.5, 90, 372, 104, ['What’s left', 'to eat?'], { z: 60 });
words(25.72, 27.9, 90, 372, 104, ['One tap', 'per food.'], { z: 60 });
const foodPanel = el(); css(foodPanel, { zIndex: 20 });
const foodFrame = t => { const [a, b, c] = TL.taps.slice(4, 7); return t < a ? 0 : t < b ? 9 + (t - a) * 60 : t < c ? 90 + (t - b) * 60 : 173 + (t - c) * 60; };
function food(t) {
  const onA = t > 21.7 && t < 25.95;
  [ring, ringNum, ringSub].forEach(e => show(e, onA)); meters.forEach(m => show(m.e, onA));
  if (onA) {
    const g = k(t, 25.32, 25.86, inout), [cx, cy, r] = lerp(RING, RING2, g), w = mix(54, 36 * .829, g), R = r - w / 2, L = 2 * Math.PI * R;
    const f = 850 / 2200 * k(t, 21.85, 23.4, inout), hit = 1 + .045 * during(t, 24.12, 24.6, .12, .3), fade = 1 - k(t, 25.86, 25.94, lin);
    ring.innerHTML = `<svg width="1080" height="1920"><g transform="translate(${cx} ${cy}) scale(${hit})" opacity="${fade}" fill="none" stroke-width="${w}"><circle r="${R + w / 2 - 1}" fill="#1c1c1e" stroke="none"/><circle r="${R}" stroke="#39393d"/><circle r="${R}" stroke="#338ced" stroke-linecap="round" transform="rotate(-90)" stroke-dasharray="${f * L} ${L}"/></g></svg>`;
    text(ringNum, Math.round(mix(2200, 1350, k(t, 21.85, 23.4, inout)) / 10) * 10 === 2200 ? '2,200' : (Math.round(mix(2200, 1350, k(t, 21.85, 23.4, inout)) / 10) * 10).toLocaleString('en-US'));
    const s = r / RING[2] * hit, a = k(t, 21.8, 22.1, lin) * fade;
    css(ringNum, { transform: `translate(${cx - 260 * s}px,${cy - 100 * s}px) scale(${s})`, opacity: a }); css(ringSub, { transform: `translate(${cx - 260 * s}px,${cy + 54 * s}px) scale(${s})`, opacity: a });
    meters.forEach((m, i) => { const x = k(t, m.a, m.a + .45), o = k(t, 25.25, 25.5, lin); css(m.e, { transform: `translate(160px,${1192 + i * 124 + (1 - x) * 50}px)`, opacity: x * (1 - o) }); m.f.style.width = `${m.v * 760 * k(t, m.a + .05, m.a + .75)}px`; });
  }
  const onB = t > 25.3 && t < 28.6;
  [eat, foodPanel, goal, goalGhost].forEach(e => show(e, onB));
  if (!onB) return;
  const y = kf(t, [[25.32, 1960], [25.88, P2[1]]], out) + k(t, 27.8, 28.25, inn) * 2000, ph = [P2[0], y, P2[2]], n = foodFrame(t);
  at(eat, ...ph); frame(eatImg, 'food', n); rect(foodPanel, [0, 0, 1080, t < 27.8 ? 612 : 0], 0, 'var(--ground)');
  const a = k(t, 27.12, 27.5, inout);
  if (!show(goal, a > 0 && t < 28.14)) return show(goalGhost, false);
  show(goalGhost, t < 27.95);
  frame(goal.img, 'food', n); lift(goal, goalGhost, a, [P2[0], P2[1], P2[2]], [540 - 320 * 1.34, 860, 1.34]);
  goal.style.opacity = 1 - k(t, 27.98, 28.12, lin);
}

// ---------- 9–11  Days become the points of the chart; a typo, fixed ----------
const DONE = [1, 3, 4, 5, 7, 8, 10, 11, 12, 14, 15, 17, 18, 19, 21], RUNS = [5, 12, 19];
const CELL = 114, STEP = 124, GX = 92, GY = 806;
const cellAt = d => { const i = d + 1; return [GX + (i % 7) * STEP, GY + Math.floor(i / 7) * STEP]; }; // 1 December 2026 is a Tuesday; weeks start on Sunday
const KG = [50, 50, 52.5, 52.5, 55, 55, 57.5, 57.5, 60, 60, 62.5];
const cal = el(); css(cal, { zIndex: 40 });
const big = el('t', '0'), bigSub = el('t', 'day<br>streak'); css(big, { zIndex: 41, fontSize: '330px', lineHeight: '330px' }); css(bigSub, { zIndex: 41, fontSize: '104px', lineHeight: '112px' });
const sample = el('t', 'Sample data'); css(sample, { zIndex: 45, fontSize: '32px', fontWeight: 560, color: 'var(--sec)', letterSpacing: 0 });
words(31.2, 34.2, 90, 372, 104, ['Every lift,', 'charted.']);
words(34.28, 35.38, 90, 372, 104, ['Typed it', '<span style="color:var(--accent)">wrong?</span>']);
words(35.4, 36.4, 90, 372, 104, ['Fix it', 'later.']);
words(36.42, 37.5, 90, 372, 104, ['Everything', 'updates.']);
const DUMB = '<path d="M-15 -11v22M-23 -7v14M15 -11v22M23 -7v14M-15 0h30" stroke-width="6.5" stroke-linecap="round" fill="none"/>', RUNNER = '<circle cx="6" cy="-15" r="4.500" stroke="none"/><path d="M-10 -5l9 -4 5 9 8 3M0 -8l-4 12 8 6 -2 11M-6 8l-4 7h-8" stroke-width="5" stroke-linecap="round" stroke-linejoin="round" fill="none"/>';
const X = i => 170 + i * 74.5;
function days(t) {
  const on = t > 27.9 && t < 37.75; [cal, sample].forEach(e => show(e, on)); [big, bigSub].forEach(e => show(e, on && t < 31.2));
  if (!on) return;
  const n = Math.round(51 * k(t, 28.4, 29.9, inout)), a = k(t, 28.15, 28.5) * (1 - k(t, 30.8, 31.05, inn));
  text(big, String(n)); at(big, 82, 372 + (1 - a) * 60); big.style.opacity = a; at(bigSub, mix(640, 500, k(t, 29.6, 29.95, inout)), 430 + (1 - a) * 60); bigSub.style.opacity = a;
  at(sample, 92, 1440); sample.style.opacity = k(t, 28.5, 28.9, lin) * (1 - k(t, 37.3, 37.5, lin));
  // The scale of the chart: kilograms at the bottom and the top.
  const bad = k(t, 34.02, 34.5) - k(t, 36.34, 36.86, inout), c = clamp(bad);
  const lo = mix(48, 0, c), hi = mix(65, 750, c), top = 760, bottom = 1360, Y = v => bottom - (v - lo) / (hi - lo) * (bottom - top);
  const toChart = i => k(t, 30.95 + i * .03, 31.55 + i * .03, inout), gone = 1 - k(t, 37.3, 37.5, lin);
  let g = '';
  const grid = k(t, 31.35, 31.8, lin) * gone;
  if (grid > 0) {
    const line = (v, o) => o > .01 && Y(v) > top - 4 && Y(v) < bottom + 4 ? `<g opacity="${o * grid}"><path d="M170 ${Y(v)}H930" stroke="#3a3a3d" stroke-width="2"/><text x="146" y="${Y(v) + 12}" text-anchor="end" font-size="34" font-weight="560" fill="rgba(235,235,245,.62)">${v}</text></g>` : '';
    [50, 55, 60, 65].forEach(v => g += line(v, 1 - clamp(c * 5))); [0, 250, 500, 750].forEach(v => g += line(v, clamp(c * 1.6 - .6)));
    g += `<text x="92" y="676" font-size="38" font-weight="560" fill="rgba(235,235,245,.62)" opacity="${grid}">Barbell Bench Press, heaviest set (kg)</text>`;
  }
  // Weekday letters and the days still to come.
  const head = k(t, 28.35, 28.7, lin) * (1 - k(t, 30.8, 31.05, lin));
  if (head > 0) {
    'SMTWTFS'.split('').forEach((d, i) => g += `<text x="${GX + i * STEP + CELL / 2}" y="${GY - 26}" text-anchor="middle" font-size="34" font-weight="620" fill="rgba(235,235,245,.62)" opacity="${head}">${d}</text>`);
    for (let d = 1; d <= 31; d++) if (!DONE.includes(d)) { const [x, y] = cellAt(d); g += `<text x="${x + CELL / 2}" y="${y + 50}" text-anchor="middle" font-size="38" font-weight="560" fill="#fff" opacity="${head * (d < 21 ? .85 : .32)}">${d}</text>`; }
  }
  // The green bar breaks into days; eleven of them become the chart's points.
  const pts = KG.map((v, i) => [X(i), Y(i === 10 ? v + (625 - 62.5) * bad : v)]);
  const draw = k(t, 31.95, 32.95, inout);
  if (draw > 0) { let len = 0; const seg = pts.slice(1).map((p, i) => Math.hypot(p[0] - pts[i][0], p[1] - pts[i][1])); len = seg.reduce((x, y) => x + y, 0); g += `<path d="M${pts.map(p => p.join(' ')).join('L')}" fill="none" stroke="#338ced" stroke-width="9" stroke-linejoin="round" stroke-linecap="round" stroke-dasharray="${draw >= 1 ? 'none' : `${draw * len} ${len}`}" opacity="${gone}"/>`; }
  DONE.forEach((d, i) => {
    const p = k(t, 28.02 + i * .035, 28.5 + i * .035, inout), [x1, y1] = cellAt(d), j = i - 4;
    const a0 = [111 + (506 - 478) * 1.34 + i * 52.7, 860 + 88 * 1.34, 52.9, 30], q = j >= 0 ? toChart(j) : 0, fade = j < 0 ? 1 - k(t, 30.85, 31.15, lin) : 1;
    let [x, y, w, h] = lerp(a0, [x1, y1, CELL, CELL], p);
    if (t < 27.97 || fade <= 0) return;
    const live = d === 21 ? 1 : 0, sz = i === 14 && t > 33 ? 34 + 14 * Math.exp(-7 * (t - 33)) : 28;
    if (j >= 0) [x, y, w, h] = lerp([x, y, w, h], [pts[j][0] - sz / 2, pts[j][1] - sz / 2, sz, sz], q);
    const wrong = j === 10 ? c : 0, fill = q > 0 ? rgb(C.day, wrong > .3 ? C.accent : C.blue, q) : rgb(C.green, C.day, p);
    g += `<g opacity="${fade * gone}"><rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${mix(mix(0, 20, p), sz / 2, q)}" fill="${fill}" ${live && q < .5 && p > .9 ? 'stroke="#ff4d4d" stroke-width="5"' : ''}/>`;
    const ink = k(p, .75, 1, lin) * (1 - clamp(q * 4));
    if (ink > 0) g += `<g opacity="${ink}"><text x="${x + w / 2}" y="${y + 50}" text-anchor="middle" font-size="38" font-weight="${live ? 800 : 600}" fill="#fff">${d}</text><g transform="translate(${x + w / 2} ${y + 82})" stroke="#30d158" fill="#30d158">${RUNS.includes(d) ? RUNNER : DUMB}</g></g>`;
    g += '</g>';
  });
  // The newest lift, named.
  const tag = k(t, 32.95, 33.3) * gone;
  if (tag > 0) { const [x, y] = pts[10], v = c > .5 ? '625 kg' : '62.5 kg'; g += `<text x="${x - 40}" y="${y + (c > .5 ? 20 : -34)}" text-anchor="end" font-size="76" font-weight="820" stroke="#060203" stroke-width="18" paint-order="stroke" fill="${c > .5 ? '#ff4d4d' : '#fff'}" opacity="${tag}">${v}</text>`; }
  cal.innerHTML = `<svg width="1080" height="1920" font-family="SF" style="font-variant-numeric:tabular-nums">${g}</svg>`;
}
const dialog = piece([0, 0, 960, 646], null, 104); css(dialog, { zIndex: 46 }); at(dialog.img, 0, 0);
const DIALOG = [70, 1000, .74];
function typo(t) {
  if (!show(dialog, t > 34.95 && t < 36.75)) return;
  frame(dialog.img, 'typo', 12 + Math.max(0, t - 35.45) * 46);
  const y = mix(1960, DIALOG[1], spring(t, 34.98, 8, 10)) + k(t, 36.28, 36.62, inn) * 1000;
  at(dialog, DIALOG[0], y, DIALOG[2]); dialog.style.boxShadow = '0 30px 90px rgba(0,0,0,.7)';
}

// ---------- 12  Three promises ----------
const bands = [['No account.', C.deep, '#fff', 37.52], ['No network.', C.white, '#000', 38.5], ['No tracking.', C.card, '#fff', 39.05]].map(([s, c, ink, a], i) => {
  const e = el('box', `<div class="t">${s}</div>`), w = e.firstChild; css(e, { zIndex: 50 + i }); css(w, { position: 'absolute', left: '90px', fontSize: '142px', lineHeight: '160px', color: ink });
  return { e, w, c, a };
});
const outBg = el(); css(outBg, { zIndex: 49 });
function promise(t) {
  const on = t > 37.4 && t < 40.96, o = S.outro;
  bands.forEach(b => show(b.e, on && t > b.a - .1));
  if (!on) return;
  const [p1, p2, p3] = bands.map(b => k(t, b.a, b.a + .38, inout)), shut = k(t, o - .08, o + .42, inout);
  const y1 = mix(mix(1920, 960, p2), 700, p3), y2 = mix(1920, 1070, p3);
  const box = [[mix(1920, 0, p1), y1], [y1, y2], [y2, 1920]], line = [[533, 551], [551, 569], [569, 588]];
  bands.forEach((b, i) => {
    const [a, z] = lerp(box[i], line[i], shut), x = 0, w = 1080;
    rect(b.e, [x, a, w, Math.max(0, z - a) + (shut < 1 ? 1 : 0)], 0, `rgb(${lerp(b.c, C.white, k(t, o + .26, o + .42, lin)).map(Math.round)})`);
    const mid = [mix(mix(880, 640, p2), 530, p3), mix(1200, 885, p3), 1240][i];
    css(b.w, { top: `${mid - 80 - a}px`, opacity: 1 - k(t, o - .1, o + .1, lin), transform: `translateY(${(1 - k(t, b.a + .08, b.a + .5)) * 90}px)` });
  });
}

// ---------- 13  End card ----------
words(41.0, 99, 0, 812, 156, ['Makeitisie'], { center: 1 });
words(41.86, 99, 0, 1008, 76, ['Free on GitHub'], { center: 1, weight: 700 });
const url = el('t', 'github.com/vviet2307/makeitisie'); css(url, { zIndex: 60, background: '#fff', color: '#000', fontSize: '45px', lineHeight: '104px', padding: '0 44px', borderRadius: '30px', fontWeight: 700, letterSpacing: '-.01em' });
function outro(t) {
  const o = S.outro;
  if (show(outBg, t > o - .1)) rect(outBg, [0, 0, 1080, 1920], 0, 'var(--deep)');
  if (!show(url, t > 41.98)) return;
  const a = k(t, 41.98, 42.45); css(url, { transform: `translate(${540 - url.offsetWidth / 2}px,${1140 + (1 - a) * 40}px)`, opacity: a });
}

// ---------- A finger, where a tap happens ----------
const finger = el(), ripple = el(); css(finger, { zIndex: 80, width: '104px', height: '104px', borderRadius: '50%', background: 'rgba(255,255,255,.32)', border: '3px solid rgba(255,255,255,.85)' }); css(ripple, { zIndex: 79, width: '104px', height: '104px', borderRadius: '50%', border: '5px solid #fff' });
const D = DIALOG, TAPS = [[600, -700 + 2045 * P1], [302, 1290], [642, 1290], [302, 1290], [40 + 276 * .829, -20 + 1636 * .829], [40 + 661 * .829, -20 + 1636 * .829], [40 + 1012 * .829, -20 + 1636 * .829], [D[0] + 700 * D[2], D[1] + 524 * D[2]]];
function touch(t) {
  const i = TL.taps.findIndex(a => t > a - .42 && t < a + .4);
  if (!show(finger, i >= 0)) return show(ripple, false);
  const a = TL.taps[i], next = TL.taps[i + 1], chained = next && next - a < .7, prev = TL.taps[i - 1], from = prev && a - prev < .7;
  let [x, y] = TAPS[i];
  if (from && t < a) [x, y] = lerp(TAPS[i - 1], TAPS[i], k(t, a - .3, a - .05, inout));
  const p = during(t, a - .07, a + .12, .06, .1), show1 = (from ? 1 : k(t, a - .4, a - .15)) * (chained ? 1 : 1 - k(t, a + .15, a + .35, lin)), s = mix(1, .8, p);
  css(finger, { transform: `translate(${x - 52 * s}px,${y - 52 * s}px) scale(${s})`, opacity: show1 });
  const r = k(t, a, a + .38), rs = mix(.8, 2, r); show(ripple, t > a);
  css(ripple, { transform: `translate(${TAPS[i][0] - 52 * rs}px,${TAPS[i][1] - 52 * rs}px) scale(${rs})`, opacity: .8 * (1 - r) });
}

window.seek = async t => {
  waiting = [];
  hook(t); weight(t); resting(t); lockScreen(t); duo(t); food(t); days(t); typo(t); promise(t); outro(t); drawBar(t); touch(t); drawWords(t);
  await Promise.all(waiting);
};
window.ready = (async () => { await document.fonts.load('800 40px SF'); await document.fonts.load('700 40px SFR'); await Promise.all([...document.images].filter(i => i.src).map(i => i.decode())); await seek(0); })();
