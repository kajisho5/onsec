// App Store のヘッダー動画（3840×1646、16 秒くり返し、30 fps、音なし）と検索結果の画像（3840×2560）を作る。
// 元は docs/appstore/creative/stage.html。日本語と英語の両方を作る。
// 使い方：node scripts/appstore/creative.cjs <出力先> [ja|en]（Playwright と ffmpeg を使う）
const { chromium } = require('playwright');
const { execFileSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '../..');
const out = path.resolve(process.argv[2] || 'creative-out');
const FPS = 30;
const LOOP = 16;

(async () => {
  fs.mkdirSync(out, { recursive: true });
  const b = await chromium.launch();
  for (const lang of process.argv[3] ? [process.argv[3]] : ['ja', 'en']) {
    for (const kind of ['search', 'header']) {
      const vp = kind === 'header' ? { width: 1920, height: 823 } : { width: 1920, height: 1280 };
      const p = await b.newPage({ viewport: vp, deviceScaleFactor: 2 });
      await p.goto(`file://${root}/docs/appstore/creative/stage.html?lang=${lang}&kind=${kind}`);
      await p.evaluate(() => window.ready);
      if (kind === 'search') {
        const f = path.join(out, `search-${lang}.png`);
        await p.screenshot({ path: f });
        // 3840×1646 の 21:9 は 1920×823 の 2 倍で 1646 になる。検索結果は 3840×2560
        execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', f, '-vf', 'scale=3840:2560', path.join(out, `search-${lang}.jpg`)]);
        fs.unlinkSync(f);
      } else {
        const dir = fs.mkdtempSync(path.join(out, `frames-${lang}-`));
        for (let i = 0; i < LOOP * FPS; i++) {
          await p.evaluate((t) => window.render(t), i / FPS);
          await p.screenshot({ path: path.join(dir, `${String(i).padStart(4, '0')}.png`) });
        }
        // H.264（High、yuv420p）、30 fps、無音の AAC を付ける（App Store の動画は音声トラックが要る）
        execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', String(FPS), '-i', path.join(dir, '%04d.png'),
          '-f', 'lavfi', '-i', 'anullsrc=channel_layout=stereo:sample_rate=48000',
          '-vf', 'scale=3840:1646:flags=lanczos', '-c:v', 'libx264', '-profile:v', 'high', '-pix_fmt', 'yuv420p', '-crf', '16',
          '-r', String(FPS), '-c:a', 'aac', '-b:a', '128k', '-shortest', '-movflags', '+faststart', path.join(out, `header-${lang}.mp4`)]);
        fs.rmSync(dir, { recursive: true });
      }
      await p.close();
      console.log(lang, kind, 'done');
    }
  }
  await b.close();
})();
