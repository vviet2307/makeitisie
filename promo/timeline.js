// Shared by the page (what moves) and sound.mjs (what sounds), in seconds.
// 120 BPM: a beat is 0.5 s, and scenes start on beats.
globalThis.TL = {
  duration: 45,
  scenes: { hook: 0, name: 2.5, weight: 4.5, log: 7.5, rest: 9.5, lock: 14, duo: 17, food: 21.5, streak: 28, chart: 31, fix: 34, promise: 37.5, outro: 40.5 },
  // Voice lines (voice/<name>.wav) and when each starts. The picture follows them.
  voice: { hook: .25, weight: 2.65, log: 7.62, rest: 9.9, lock: 14.35, duo: 17.4, food: 21.9, streak: 28.35, chart: 31.4, fix: 34.3, promise: 37.7, end: 40.9 },
  // Plates slide onto the barbell, one per chapter.
  plates: [5, 9.7, 14.2, 17.3, 21.9, 28.2],
  taps: [8.5, 18.5, 19.5, 20.5, 25.9, 26.4, 26.9, 36.2],
  dings: [8.6, 12.2, 27.2, 33, 36.6],
  whooshes: [2.4, 4.5, 7.6, 9.4, 13.9, 16.9, 21.4, 27.8, 30.9, 37.4, 40.4],
  slams: [2.6, 12.2, 37.7, 38.7, 39.25, 40.95],
};
