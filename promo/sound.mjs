// node sound.mjs out.wav [voice|music] → the soundtrack, from timeline.js.
// Music and effects are synthesised here. The voice lines in voice/ were made
// with Kokoro (an open text-to-speech model, voice "af_heart"). Needs ffmpeg.
import { execFileSync } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import './timeline.js';

const SR = 48000, N = Math.round(TL.duration * SR), TAU = 2 * Math.PI;
const L = new Float32Array(N), R = new Float32Array(N), sendL = new Float32Array(N), sendR = new Float32Array(N);
const duck = new Float32Array(N).fill(1);
let seed = 7; const rnd = () => ((seed = (seed * 16807) % 2147483647) / 2147483647) * 2 - 1;
const hz = n => 440 * 2 ** ((n - 69) / 12);
/** Mixes fn(seconds) in at `at`. */
function play(at, len, gain, fn, { pan = 0, send = 0, ducked = false } = {}) {
  const s = Math.round(at * SR), n = Math.min(Math.round(len * SR), N - s), gl = gain * Math.min(1, 1 - pan), gr = gain * Math.min(1, 1 + pan);
  for (let i = Math.max(0, -s); i < n; i++) {
    const v = fn(i / SR) * (ducked ? duck[s + i] : 1);
    L[s + i] += v * gl; R[s + i] += v * gr; sendL[s + i] += v * gl * send; sendR[s + i] += v * gr * send;
  }
}
const lowpass = () => { let y1 = 0, y2 = 0; return (x, f) => { const a = 1 - Math.exp(-TAU * f / SR); y1 += a * (x - y1); y2 += a * (y1 - y2); return y2; }; };
const saw = p => 2 * (p % 1) - 1;

// ---------- Instruments ----------
const kick = (at, g = .85) => { let p = 0; play(at, .32, g, t => { p += (46 + 130 * Math.exp(-t * 38)) / SR; return Math.sin(TAU * p) * Math.exp(-t * 9) + rnd() * .25 * Math.exp(-t * 400); });
  const s = Math.round(at * SR); for (let i = 0; i < .24 * SR && s + i < N; i++) duck[s + i] = Math.min(duck[s + i], .3 + .7 * (i / (.24 * SR))); };
const hat = (at, g = .1, d = 55) => { let y = 0; play(at, .12, g, t => { const x = rnd(), h = x - y; y = x; return h * Math.exp(-t * d); }, { pan: .15 }); };
const clap = (at, g = .3) => { const f = lowpass(); let hp = 0; play(at, .25, g, t => { const x = f(rnd(), 5200); hp += .12 * (x - hp); return (x - hp) * (Math.exp(-t * 20) + .7 * Math.exp(-((t - .012) ** 2) * 9e4)); }, { send: .3 }); };
const bass = (at, n, len, g = .34) => { const f = lowpass(); const h = hz(n); play(at, len, g, t => f(saw(t * h) + saw(t * h * 1.006) + .9 * Math.sin(TAU * t * h), 190 + 700 * Math.exp(-t * 14)) * Math.min(1, t * 300, (len - t) * 80), { ducked: true }); };
const pad = (at, notes, len, g = .05, open = 900) => notes.forEach((n, j) => [-.4, .4].forEach(pan => { const f = lowpass(), h = hz(n) * (1 + pan * .006); play(at, len, g, t => f(saw(t * h + j * .3), open) * Math.min(1, t * 5, (len - t) * 5), { pan, send: .5, ducked: true }); }));
const pluck = (at, n, g = .1, pan = 0) => { const f = lowpass(), h = hz(n); play(at, .4, g, t => f(saw(t * h) + saw(t * h * 1.004), 500 + 4200 * Math.exp(-t * 18)) * Math.exp(-t * 9), { pan, send: .45, ducked: true }); };
const boom = (at, g = .9) => { let p = 0; const f = lowpass(); play(at, 1.6, g, t => { p += (34 + 70 * Math.exp(-t * 16)) / SR; return Math.sin(TAU * p) * Math.exp(-t * 3.2) + f(rnd(), 1800) * .8 * Math.exp(-t * 12); }, { send: .35 }); };
const whoosh = (at, len = .62, g = .3) => { const f = lowpass(); let hp = 0; play(at - .1, len, g, t => { const e = Math.sin(Math.PI * t / len) ** 2, x = f(rnd(), 500 + 5200 * e); hp += .05 * (x - hp); return (x - hp) * e; }, { send: .25 }); };
const riser = (at, len, g = .16) => { const f = lowpass(); play(at, len, g, t => f(rnd() + .3 * saw(t * (110 + 330 * (t / len) ** 2)), 300 + 7000 * (t / len) ** 2) * (t / len) ** 2, { send: .3 }); };
const tap = at => play(at, .06, .4, t => (Math.sin(TAU * 1500 * t) + .4 * rnd()) * Math.exp(-t * 110), { send: .1 });
const ding = at => [81, 88].forEach((n, i) => play(at + i * .08, .9, .13, t => (Math.sin(TAU * hz(n) * t) + .25 * Math.sin(TAU * 2 * hz(n) * t)) * Math.exp(-t * 6), { send: .5, pan: i ? .2 : -.2 }));
const clank = at => [523, 1187, 1933, 2741].forEach((f, i) => play(at, .5, .07, t => Math.sin(TAU * f * t) * Math.exp(-t * (9 + i * 5)), { send: .3 }));

// ---------- Arrangement: A minor, 120 beats a minute, one chord a bar ----------
const CHORDS = [[33, [57, 60, 64]], [29, [57, 60, 65]], [36, [55, 60, 64]], [31, [55, 59, 62]]];
const S = TL.scenes, START = S.weight, near = x => Math.abs(x - Math.round(x)) < .01;
const REST = t => t >= S.rest && t < S.lock, BREAK = t => t >= S.promise;
// The wheel of weights clicks as it slows down.
for (let i = 1; i < 9; i++) tap(1.95 * (1 - (1 - i / 9) ** .25) - .25 + .03);
pad(0, [45, 52], S.name, .05, 420); riser(1.2, S.name - 1.2, .13);
pad(S.name, [45, 57, 60, 64], 2, .05, 800); riser(3.4, 1.1, .1);
[2.78, 2.9, 41.12, 41.25].forEach(clank);
TL.slams.forEach((t, i) => boom(t, i > 1 && i < 5 ? .5 : .75)); boom(START, .6); boom(S.lock, .6);
for (let b = START; b < S.outro - .01; b += .5) {
  const beat = Math.round((b - START) * 2), rest = REST(b);
  if (BREAK(b)) continue;
  if (!rest || near(beat / 4)) kick(b);
  if (b >= S.log && !rest && beat % 2) clap(b);
  if (b >= S.weight + 1) { hat(b + .25, .12, 40); if (b >= S.lock) { hat(b + .125, .045); hat(b + .375, .045); } }
}
for (let at = START, bar = 0; at < S.outro - .01; at += 2, bar++) {
  const [root, notes] = CHORDS[bar % 4], len = Math.min(2, S.outro - at), rest = REST(at + .99);
  pad(at, notes, len, .045, rest ? 650 : at >= S.food ? 1700 : 1000);
  if (!BREAK(at)) for (const [o, d] of rest ? [[0, 1.8]] : [[0, .35], [.5, .2], [.75, .2], [1.25, .2], [1.5, .4]]) if (o < len && !BREAK(at + o)) bass(at + o, root + (o === 1.5 ? 12 : 0), d);
  if (at >= S.rest && !BREAK(at)) for (let i = 0; i < 8; i++) if (!BREAK(at + i * .25)) pluck(at + i * .25, notes[[0, 1, 2, 1, 2, 0, 1, 2][i]] + (i % 3 === 2 ? 24 : 12), rest ? .055 : .08, i % 2 ? .35 : -.35);
}
riser(39.2, 1.7, .11);
pad(40.95, [45, 52, 57, 60, 64, 71], TL.duration - 40.95, .055, 1500);
[69, 72, 76, 81].forEach((n, i) => pluck(43.1 + i * .25, n, .1, i % 2 ? .3 : -.3));
TL.plates.forEach(clank); TL.taps.forEach(tap); TL.dings.forEach(ding); TL.whooshes.forEach(t => whoosh(t));

// ---------- Reverb ----------
for (const [src, dst, off] of [[sendL, L, 0], [sendR, R, 23]]) {
  const wet = new Float32Array(N);
  for (const d of [1687, 1601, 2053, 2251]) { const b = new Float32Array(d + off); let i = 0, lp = 0; for (let n = 0; n < N; n++) { const y = b[i]; lp += .45 * (y - lp); b[i] = src[n] + lp * .8; wet[n] += y * .25; i = (i + 1) % b.length; } }
  for (const d of [347, 113]) { const b = new Float32Array(d); let i = 0; for (let n = 0; n < N; n++) { const y = b[i], x = wet[n]; b[i] = x + y * .5; wet[n] = y - x * .5; i = (i + 1) % d; } }
  for (let n = 0; n < N; n++) dst[n] += wet[n] * .55;
}

// ---------- Voice: same level for every line, music dips under it ----------
const here = fileURLToPath(new URL('.', import.meta.url)), voice = new Float32Array(N), talk = new Float32Array(N);
for (const [name, at] of Object.entries(TL.voice)) {
  const raw = execFileSync('ffmpeg', ['-loglevel', 'error', '-i', `${here}voice/${name}.wav`, '-af', 'highpass=f=85,equalizer=f=3200:t=q:w=1.2:g=2.5,acompressor=threshold=-22dB:ratio=3:attack=6:release=120,aresample=48000', '-ac', '1', '-f', 'f32le', '-'], { maxBuffer: 1 << 28 });
  const x = new Float32Array(raw.buffer.slice(raw.byteOffset, raw.byteOffset + raw.length)), s = Math.round(at * SR);
  // Level by the loud parts only, so pauses don't count.
  const win = SR / 20, rms = []; for (let i = 0; i + win < x.length; i += win) { let e = 0; for (let j = 0; j < win; j++) e += x[i + j] ** 2; rms.push(Math.sqrt(e / win)); }
  const top = Math.max(...rms), loud = rms.filter(v => v > top * .2), gain = .17 / Math.sqrt(loud.reduce((a, v) => a + v * v, 0) / loud.length);
  for (let i = 0; i < x.length && s + i < N; i++) voice[s + i] += x[i] * gain;
  for (let i = Math.max(0, s - .06 * SR); i < Math.min(N, s + x.length); i++) talk[i] = 1;
}
const only = process.argv[3], bed = .72; // the music's level next to the voice
let dip = 0;
const mixL = new Float32Array(N), mixR = new Float32Array(N);
for (let n = 0; n < N; n++) {
  dip += (talk[n] - dip) * (1 - Math.exp(-1 / (SR * (talk[n] > dip ? .05 : .22))));
  const m = only === 'voice' ? 0 : bed * (1 - .6 * dip), v = only === 'music' ? 0 : voice[n];
  mixL[n] = Math.tanh(L[n] * .8) * m + v; mixR[n] = Math.tanh(R[n] * .8) * m + v;
}
// A limiter with a short look-ahead keeps peaks under −1 dB.
const CEIL = .8, LOOK = 240, drive = 1.02; let g = 1;
const need = n => Math.min(1, CEIL / (Math.max(Math.abs(mixL[n]), Math.abs(mixR[n]), 1e-9) * drive));
const pcm = [new Float32Array(N), new Float32Array(N)], ahead = new Float32Array(N).fill(1);
for (let n = 0; n < N; n++) { const q = need(n); if (q < 1) for (let j = Math.max(0, n - LOOK); j <= n; j++) ahead[j] = Math.min(ahead[j], mix1(q, (n - j) / LOOK)); }
function mix1(q, away) { return q + (1 - q) * away; }
for (let n = 0; n < N; n++) { g = Math.min(ahead[n], g + (1 - g) * 2e-4); const f = Math.min(1, (N - n) / (.9 * SR)); pcm[0][n] = mixL[n] * drive * g * f; pcm[1][n] = mixR[n] * drive * g * f; }

const wav = Buffer.alloc(44 + N * 4);
wav.write('RIFF', 0); wav.writeUInt32LE(36 + N * 4, 4); wav.write('WAVEfmt ', 8); wav.writeUInt32LE(16, 16); wav.writeUInt16LE(1, 20); wav.writeUInt16LE(2, 22);
wav.writeUInt32LE(SR, 24); wav.writeUInt32LE(SR * 4, 28); wav.writeUInt16LE(4, 32); wav.writeUInt16LE(16, 34); wav.write('data', 36); wav.writeUInt32LE(N * 4, 40);
for (let n = 0; n < N; n++) pcm.forEach((c, i) => wav.writeInt16LE(Math.round(Math.max(-1, Math.min(1, c[n])) * 32767), 44 + n * 4 + i * 2));
writeFileSync(process.argv[2], wav);
