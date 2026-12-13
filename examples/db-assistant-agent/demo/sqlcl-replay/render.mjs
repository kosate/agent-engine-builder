// Run from a Stageshow playground containing this scene. See REHEARSAL.md.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { launch } from '../../scripts/browser.mjs';

const [lang, output] = process.argv.slice(2);
assert.ok(['en', 'ko'].includes(lang) && output, 'Usage: node render.mjs en|ko OUTPUT_DIRECTORY');
const dest = path.resolve(output);
const ffmpeg = process.env.FFMPEG || 'ffmpeg';
const url = new URL(process.env.STAGESHOW_URL || 'http://127.0.0.1:5173/');
url.search = new URLSearchParams({ capture: 'sqlcl-replay', lang, frames: '1' });
const temporary = fs.mkdtempSync(path.join(os.tmpdir(), 'sqlcl-frames-'));
const base = 'top-sql.' + lang;
fs.mkdirSync(dest, { recursive: true });

function encode(args) {
  execFileSync(ffmpeg, ['-nostdin', '-hide_banner', '-loglevel', 'error', '-y', ...args], { stdio: 'inherit' });
}

// GIF time on the left, original scene time on the right. Give the answers reading time.
const preview = [[0, 0], [1, 2.22], [2.1, 4.65], [2.75, 5.6], [3.25, 6.88],
  [4.35, 9.2], [5.75, 13.34], [6.5, 15.22], [7.28, 16.65], [8.58, 20.38],
  [9.35, 21.5], [10, 23.85], [11.65, 27.35], [12.45, 29.1], [13.35, 30.85],
  [14.05, 32.32], [16, 35]];
function previewTime(seconds) {
  const i = preview.findIndex(pair => pair[0] > seconds);
  if (i < 1) return 35;
  const [a, x] = preview[i - 1], [b, y] = preview[i];
  return x + (y - x) * (seconds - a) / (b - a);
}

async function frames(browser, name, viewport, scale, count, timeAt) {
  const folder = path.join(temporary, name);
  fs.mkdirSync(folder);
  const page = await browser.newPage({ viewport, deviceScaleFactor: scale });
  try {
    await page.goto(url.toString());
    await page.waitForFunction(() => typeof window.seekSqlclReplay === 'function');
    await page.evaluate(() => document.fonts.ready);
    const clip = await page.locator('.ss-stage').boundingBox();
    assert.ok(clip);
    const cdp = await page.context().newCDPSession(page);
    let previous, previousFile;
    for (let i = 0; i < count; i++) {
      const signature = await page.evaluate(t => {
        window.seekSqlclReplay(t);
        return document.querySelector('.ss-stage').innerHTML;
      }, timeAt(i));
      const file = path.join(folder, String(i).padStart(4, '0') + '.jpg');
      if (signature === previous) {
        fs.linkSync(previousFile, file);
      } else {
        const { data } = await cdp.send('Page.captureScreenshot', {
          format: 'jpeg', quality: 96, fromSurface: true, captureBeyondViewport: true,
          clip: { ...clip, scale },
        });
        fs.writeFileSync(file, Buffer.from(data, 'base64'));
        previous = signature;
        previousFile = file;
      }
    }
    return path.join(folder, '%04d.jpg');
  } finally { await page.close(); }
}

function makeGif(input, width, file) {
  const read = ['-framerate', '25/2', '-i', input];
  const palette = path.join(temporary, 'palette.png');
  const resize = 'scale=' + width + ':-1:flags=lanczos';
  encode([...read, '-vf', resize + ',palettegen=stats_mode=full', '-frames:v', '1', palette]);
  encode([...read, '-i', palette, '-filter_complex',
    '[0:v]' + resize + '[scaled];[scaled][1:v]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle',
    '-loop', '0', file]);
}

const browser = await launch();
try {
  const wide = { width: 640, height: 360 };
  const movieFrames = await frames(browser, 'movie', wide, 3, 1050, i => i / 30);
  const movie = path.join(dest, base + '.mp4');
  encode(['-framerate', '30', '-i', movieFrames, '-an', '-vf', 'scale=out_color_matrix=bt709,setsar=1',
    '-c:v', 'libx264', '-crf', '16', '-preset', 'fast', '-threads', '3', '-pix_fmt', 'yuv420p',
    '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-movflags', '+faststart', movie]);
  encode(['-ss', '26', '-i', movie, '-frames:v', '1', '-vf', 'scale=1280:720', path.join(dest, base + '.png')]);
  const gifTime = i => previewTime(i * .08);
  const wideFrames = await frames(browser, 'preview', wide, 2, 200, gifTime);
  makeGif(wideFrames, 800, path.join(dest, base + '.gif'));
  const compactFrames = await frames(browser, 'compact', { width: 390, height: 415 }, 2, 200, gifTime);
  makeGif(compactFrames, 780, path.join(dest, base + '.compact.gif'));
  console.log(lang + ' exported 35 s video, poster and both 16 s previews');
} finally {
  await browser.close();
  fs.rmSync(temporary, { recursive: true, force: true });
}
