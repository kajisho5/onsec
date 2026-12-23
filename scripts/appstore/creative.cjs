// App Store のヘッダー動画（3840×1646、16 秒くり返し、30 fps、音なし）と検索結果の画像（3840×2560）を作る。
// 元は docs/appstore/creative/stage.html。日本語と英語の両方を、<出力先>/<App Store の言語>/header.mp4・search.png に置く。
// 送るのは scripts/asc_creative.py（appstore-prepare から動く）。
// 使い方：node scripts/appstore/creative.cjs <出力先> [ja|en] [still]（Playwright と ffmpeg を使う）
//   still：動画を作らず、場面ごとの絵だけを <出力先>/<言語>/header-<秒>.png に出す（見た目を確かめるとき）
const { chromium } = require('playwright');
const { execFileSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '../..');
const [outArg, ...rest] = process.argv.slice(2);
const base = path.resolve(outArg || 'creative-out');
const still = rest.includes('still');
const langs = rest.filter((a) => a === 'ja' || a === 'en');
const FPS = 30;
const LOOP = 16;
const LOCALE = { ja: 'ja', en: 'en-US' };

(async () => {
  const b = await chromium.launch();
  let bad = 0;
  for (const lang of langs.length ? langs : ['ja', 'en']) {
    const out = path.join(base, LOCALE[lang]);
    fs.mkdirSync(out, { recursive: true });
    for (const kind of ['search', 'header']) {
      const vp = kind === 'header' ? { width: 1920, height: 823 } : { width: 1920, height: 1280 };
      const p = await b.newPage({ viewport: vp, deviceScaleFactor: 2 });
      await p.goto(`file://${root}/docs/appstore/creative/stage.html?lang=${lang}&kind=${kind}`);
      await p.evaluate(() => window.ready);
      const problems = await p.evaluate(() => window.problems());
      for (const m of problems) console.log(lang, kind, m);
      bad += problems.length;
      if (kind === 'search') {
        await p.screenshot({ path: path.join(out, 'search.png') });
      } else if (still) {
        for (const t of [1.5, 5.8, 8.5, 9.6, 10.8, 12.1, 14.5]) {
          await p.evaluate((x) => window.render(x), t);
          await p.screenshot({ path: path.join(out, `header-${t}.png`) });
        }
      } else {
        const dir = fs.mkdtempSync(path.join(out, 'frames-'));
        for (let i = 0; i < LOOP * FPS; i++) {
          await p.evaluate((t) => window.render(t), i / FPS);
          await p.screenshot({ path: path.join(dir, `${String(i).padStart(4, '0')}.png`) });
        }
        // H.264（High、yuv420p）、30 fps、無音の AAC を付ける（App Store の動画は音声トラックが要る）
        execFileSync('ffmpeg', ['-nostdin', '-y', '-loglevel', 'error', '-framerate', String(FPS), '-i', path.join(dir, '%04d.png'),
          '-f', 'lavfi', '-i', 'anullsrc=channel_layout=stereo:sample_rate=48000',
          '-vf', 'scale=3840:1646:flags=lanczos', '-c:v', 'libx264', '-profile:v', 'high', '-pix_fmt', 'yuv420p', '-crf', '16',
          '-r', String(FPS), '-c:a', 'aac', '-b:a', '128k', '-shortest', '-movflags', '+faststart', path.join(out, 'header.mp4')]);
        fs.rmSync(dir, { recursive: true });
      }
      await p.close();
      console.log(lang, kind, 'done');
    }
  }
  await b.close();
  if (bad) process.exit(1);
})();
