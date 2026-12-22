// Draws the guide video. Real screens are in clips/, filmed from the app in the
// iOS Simulator with sample data; the rest is drawn by index.html and scenes.js.
// Needs macOS (system fonts), ffmpeg and Playwright (`npm i playwright`, or
// PLAYWRIGHT=/path/to/playwright).
//
//   node render.mjs stills out/ 1.2 6.8          PNG stills at those seconds
//   node render.mjs video silent.mp4 [fps] [workers]
//   node sound.mjs sound.wav                     voice, music and effects
//   ffmpeg -i silent.mp4 -i sound.wav -c:v copy -c:a aac -b:a 256k -movflags +faststart makeitisie-guide.mp4
import { createRequire } from 'node:module';
import { spawn, execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import './timeline.js';

const require = createRequire(import.meta.url), here = fileURLToPath(new URL('.', import.meta.url));
const { chromium } = require(process.env.PLAYWRIGHT ?? 'playwright');

// The page shows single frames, so the clips are unpacked once into .frames/.
const CLIPS = { lock: ['lock', ''], activity: ['lock', 'crop=1122:470:42:1764,'], food: ['food', ''], typo: ['typo', ''], green: ['green', ''] };
const frames = {};
for (const [name, [clip, filter]] of Object.entries(CLIPS)) {
  const dir = `${here}.frames/${name}`;
  if (!existsSync(dir)) {
    mkdirSync(dir, { recursive: true });
    execFileSync('ffmpeg', ['-loglevel', 'error', '-i', `${here}clips/${clip}.mp4`, '-vf', `${filter}scale=in_color_matrix=bt709:in_range=tv,format=rgb24`, '-fps_mode', 'passthrough', '-compression_level', '1', `${dir}/%04d.png`]);
  }
  frames[name] = readdirSync(dir).length;
}

const page = async browser => {
  const p = await browser.newPage({ viewport: { width: 1080, height: 1920 } });
  p.on('pageerror', e => { console.error(e); process.exitCode = 1; });
  await p.addInitScript(f => { globalThis.FRAMES = f; }, frames);
  await p.goto(new URL('index.html', import.meta.url).href);
  await p.evaluate(() => window.ready);
  return p;
};
const [mode, target, ...rest] = process.argv.slice(2);
const browser = await chromium.launch({ args: ['--allow-file-access-from-files'] });

if (mode === 'stills') {
  mkdirSync(target, { recursive: true });
  const p = await page(browser);
  for (const t of rest) {
    await p.evaluate(x => seek(x), +t);
    await p.screenshot({ path: `${target}/${String(t).padStart(5, '0')}.png` });
  }
} else {
  const fps = +(rest[0] ?? 60), workers = +(rest[1] ?? 4), count = Math.round(TL.duration * fps);
  const chunk = Math.ceil(count / workers), dir = `${target}.parts`;
  mkdirSync(dir, { recursive: true });
  await Promise.all(Array.from({ length: workers }, async (_, w) => {
    const p = await page(browser);
    const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', fps, '-c:v', 'mjpeg', '-i', '-', '-vf', 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p', '-c:v', 'libx264', '-preset', 'medium', '-crf', '17', '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', `${dir}/${w}.mp4`], { stdio: ['pipe', 'inherit', 'inherit'] });
    for (let f = w * chunk; f < Math.min(count, (w + 1) * chunk); f++) {
      await p.evaluate(x => seek(x), f / fps);
      const shot = await p.screenshot({ type: 'jpeg', quality: 96 });
      if (!ff.stdin.write(shot)) await new Promise(r => ff.stdin.once('drain', r));
    }
    ff.stdin.end();
    await new Promise((ok, no) => ff.on('close', c => (c ? no(new Error('ffmpeg ' + c)) : ok())));
  }));
  writeFileSync(`${dir}/list.txt`, Array.from({ length: workers }, (_, w) => `file '${w}.mp4'`).join('\n'));
  await new Promise((ok, no) => spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'concat', '-i', `${dir}/list.txt`, '-c', 'copy', target], { stdio: 'inherit' }).on('close', c => (c ? no(new Error('concat')) : ok())));
  rmSync(dir, { recursive: true });
}
await browser.close();
