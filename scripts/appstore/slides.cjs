// App Store に載せる画像（iPhone 1320×2868、横の iPad 2752×2064、iPhone Duo の外側 1398×2034 と横の内側 2853×2007）を作る。アプリの画面がそのまま1枚になり、見出しを重ねる。
// 画面はシミュレーターで撮った本物（.github/workflows/store-shots.yml → docs/appstore/captures/<iphone|ipad|duo>/）。
// 数字が見出しに重なる見た目だけ、画面を縮めたり下げたりする（余った縁の埋め方は drawScreen）。
// 使い方：node scripts/appstore/slides.cjs [画面写真の場所] [書き出す場所] [iphone|ipad|duo]
const { chromium } = require('playwright');
const path = require('path');
const fs = require('fs');

const root = path.resolve(__dirname, '../..');
const [capsArg, outArg, only] = process.argv.slice(2);
const caps = path.resolve(capsArg || path.join(root, 'docs/appstore/captures'));
const out = path.resolve(outArg || path.join(root, 'docs/appstore/slides'));
const url = (p) => 'file://' + p;

const DEV = {
  iphone: { w: 440, h: 956, scale: 3, x: 32, top: 64, bottom: 56, h1: { ja: 62, en: 56 }, p: 23 },
  ipad: { w: 1376, h: 1032, scale: 2, x: 72, top: 64, bottom: 64, h1: { ja: 84, en: 80 }, p: 34 },
  // iPhone Duo：閉じたときの外側と、開いて横にしたときの内側
  outer: { w: 466, h: 678, scale: 3, x: 32, top: 44, bottom: 40, h1: { ja: 58, en: 52 }, p: 21 },
  inner: { w: 951, h: 669, scale: 3, x: 52, top: 44, bottom: 44, h1: { ja: 60, en: 56 }, p: 24 },
};
const TALL = new Set(['iphone', 'outer']); // 見出しを2行にする縦の画面
// fit：[縮める割合, 下げる量（画面の高さに対する割合）, 右へ寄せる量（幅に対する割合）]
// under：画面の下に操作のボタンがあるとき、補足の文を見出しのすぐ下に置く。stack：iPad でも見出しを2行にする
// zoom：小さくて読めない所を、画面写真から切り出して大きく重ねる。端末ごとに
//   [切り出す所 x, y, 幅, 高さ（画面写真のピクセル）, 倍率, 置く高さ（ポイント）, 画面写真の幅]。言語で行の長さが違うときは { ja, en } で分ける
// img に「-lang」が付くものは、画面の中に文字が出るので日本語と英語で撮り分けてある
// 並べる順は runway の docs/notes/store-slides.md：1 枚目は何のアプリか、2 枚目はよく使う機能、3 枚目はほかのアプリにない点。
// 検索結果では 1〜3 枚目が小さく並ぶので、見出しだけで分かるようにし、地の色もそろえる
const DARK = { bg: '#0B0C0D', fg: '#EDEAE3' };
const slides = [
  { img: 'standard', ...DARK,
    ja: ['秒まで正確な、|現場の時計。', '画面いっぱいの数字で、<br>遠くからでも読める'],
    en: ['A show clock,|to the second.', 'Digits that fill the screen,<br>readable from afar'] },
  { img: 'dual', ...DARK, fit: { iphone: [1, -0.06] },
    ja: ['時刻とTCを、|同時に。', 'SMPTE タイムコード<br>ドロップフレーム対応'],
    en: ['Clock and|timecode.', 'SMPTE timecode,<br>drop-frame included'] },
  { img: 'stopwatch-lang', ...DARK, under: true, stack: true, fit: { iphone: [0.76, 0.12] },
    ja: ['実時刻も、|記録。', 'ラップの時刻が残るストップウォッチ'],
    en: ['Every lap,|on the clock.', 'Logs the time of day of each lap'] },
  { img: 'chrome-lang', ...DARK, fit: { iphone: [0.68, 0.16], ipad: [0.66, 0.17] }, under: true,
    zoom: { iphone: [40, 252, 400, 62, 2.4, 270, 1320], ipad: { ja: [2060, 22, 640, 42, 2.8, 244, 2752], en: [1778, 22, 920, 42, 2.4, 244, 2752] } },
    ja: ['誤差まで、|数字で分かる。', 'タップで同期の状態を確認'],
    en: ['See the error|in ms.', 'Tap to check the sync'] },
  { img: 'analog-steel', ...DARK, stack: true, fit: { ipad: [0.96, 0, 0.16] },
    ja: ['アナログも、|選べる。', '文字盤は15種類'],
    en: ['Go analog,|too.', '15 dials'] },
  { img: 'aurora', bg: '#03100D', fg: '#EFFBF6',
    ja: ['背景が、|動く。', '動く背景は20種類'],
    en: ['Backgrounds|that move.', '20 animated backgrounds'] },
  { img: 'neon', bg: '#07070A', fg: '#FFFFFF', fit: { iphone: [1, -0.056] },
    ja: ['見た目は、|自由に。', 'プリセット20種、フォント47種<br>広告なし、データも集めない'],
    en: ['Make it|yours.', '20 presets, 47 fonts<br>No ads. No data collected.'] },
];
// iPhone Duo は、外側と内側を合わせて1組（10 枚まで）。この順に並ぶ。on：どちらの画面か
const pick = (img) => slides.find((s) => s.img === img);
const duo = [
  { ...pick('standard'), on: 'outer', img: 'closed-standard', fit: { outer: [0.94, 0.09] } },
  { ...pick('dual'), on: 'inner', img: 'open-dual', fit: { inner: [0.86, 0.01] } },
  { ...pick('stopwatch-lang'), on: 'inner', img: 'open-stopwatch-lang' },
  { ...pick('chrome-lang'), on: 'inner', img: 'open-chrome-lang', fit: { inner: [0.62, 0.19] },
    zoom: { inner: { ja: [1846, 36, 920, 54, 2.4, 170, 2853], en: [1368, 36, 1396, 54, 1.75, 174, 2853] } } },
  { on: 'inner', img: 'half-analog-steel', ...DARK, fit: { inner: [0.8, 0.1] }, under: true,
    ja: ['半分開いて、|机に置く。', '左右の画面に、別々の時計'],
    en: ['Half open,|on the desk.', 'A different clock on each side'] },
  { ...pick('aurora'), on: 'inner', img: 'open-aurora' },
  { ...pick('neon'), on: 'outer', img: 'closed-neon', fit: { outer: [1, 0.05] } },
];
// 組ごとの [画像の並び, 画面写真のフォルダ]
const SETS = { iphone: [slides, 'iphone'], ipad: [slides, 'ipad'], duo: [duo, 'duo'] };

function html(s, lang, dev, dir) {
  const d = DEV[dev];
  const [head, sub] = s[lang];
  const zs = (s.zoom || {})[dev];
  const z = zs && (zs[lang] || zs);
  const px = (n) => `${(n * (z ? z[4] : 1)) / d.scale}px`;
  const lines = s.stack || TALL.has(dev) ? 2 : 1;
  const under = s.under && Math.round(d.top + d.h1[lang] * 1.18 * lines + d.p * 0.5);
  const src = url(path.join(caps, dir, s.img.replace('-lang', '-' + lang) + '.png'));
  return `<!doctype html><html lang="${lang}"><meta charset="utf-8">
<link rel="stylesheet" href="${url(root)}/node_modules/@fontsource-variable/inter/wght.css">
<link rel="stylesheet" href="${url(root)}/node_modules/@fontsource-variable/noto-sans-jp/wght.css">
<style>
*{box-sizing:border-box;margin:0}
html,body{width:${d.w}px;height:${d.h}px;overflow:hidden;background:${s.bg};color:${s.fg}}
body{position:relative;font-family:"Inter Variable","Noto Sans JP Variable",sans-serif;font-feature-settings:"palt"}
img{display:none}
canvas{position:absolute;inset:0;width:100%;height:100%}
.z{position:absolute}
h1,p{position:absolute;left:${d.x}px;white-space:nowrap}
h1{top:${d.top}px;font-size:${d.h1[lang]}px;font-weight:900;line-height:1.18;letter-spacing:-.02em}
p{${under ? `top:${under}px` : `bottom:${d.bottom}px`};font-size:${d.p}px;font-weight:600;line-height:1.5}
</style><body><img src="${src}"><canvas width="${d.w * d.scale}" height="${d.h * d.scale}"></canvas>${z ? `<div class="z" style="left:${d.x}px;top:${z[5]}px;width:${px(z[2])};height:${px(z[3])};background:url(${src}) ${px(-z[0])} ${px(-z[1])} / ${px(z[6])} auto no-repeat"></div>` : ''}<h1>${head.replace('|', lines === 2 ? '<br>' : lang === 'ja' ? '' : ' ')}</h1><p>${sub}</p></body></html>`;
}

// 画面写真を置き、余った縁を埋める（ページの中で動く）。
// 縮めたときは端の色を伸ばす。位置をずらしただけのときは、粒の背景でも筋が出ないよう、画面を上下に折り返す
async function drawScreen([k, dy, dx = 0]) {
  const im = document.images[0];
  await im.decode();
  const cv = document.querySelector('canvas');
  const c = cv.getContext('2d');
  const cut = 4; // シミュレーターの画像は、角の数ピクセルが黒いことがあるので端を使わない
  const w = Math.round(cv.width * k), h = Math.round(cv.height * k);
  const x = Math.round((cv.width - w) / 2 + dx * cv.width), y = Math.round((cv.height - h) / 2 + dy * cv.height);
  const sw = im.naturalWidth - cut * 2, sh = im.naturalHeight - cut * 2;
  if (k === 1) {
    for (const j of [-1, 1]) {
      c.save();
      c.translate(0, y + j * h + h);
      c.scale(1, -1);
      c.drawImage(im, cut, cut, sw, sh, 0, 0, w, h);
      c.restore();
    }
  } else {
    // [元の位置, 元の幅, 置く位置, 置く幅]。端は1ピクセルぶんを伸ばす
    const cols = [[cut, 1, 0, x], [cut, sw, x, w], [cut + sw - 1, 1, x + w, cv.width - x - w]];
    const rows = [[cut, 1, 0, y], [cut, sh, y, h], [cut + sh - 1, 1, y + h, cv.height - y - h]];
    for (const [sx, a, dxx, dw] of cols) for (const [sy, b, dyy, dh] of rows) if (dw > 0 && dh > 0) c.drawImage(im, sx, sy, a, b, dxx, dyy, dw, dh);
  }
  c.drawImage(im, cut, cut, sw, sh, x, y, w, h);
}

(async () => {
  const browser = await chromium.launch();
  let bad = 0;
  await Promise.all(Object.entries(SETS).filter(([set]) => !only || only === set).flatMap(([set, [list, shots]]) => ['ja', 'en'].map(async (lang) => {
    const pages = {};
    const dir = path.join(out, lang, set);
    fs.mkdirSync(dir, { recursive: true });
    for (const [i, s] of list.entries()) {
      const dev = s.on || set;
      const d = DEV[dev];
      const p = (pages[dev] ||= await browser.newPage({ viewport: { width: d.w, height: d.h }, deviceScaleFactor: d.scale }));
      const tmp = path.join(dir, '.slide.html');
      fs.writeFileSync(tmp, html(s, lang, dev, shots));
      await p.goto(url(tmp));
      await p.evaluate(() => document.fonts.ready);
      await p.evaluate(drawScreen, (s.fit || {})[dev] || [1, 0]);
      await p.waitForTimeout(200);
      // はみ出しと、読み込めなかった画像を調べる
      const problems = await p.evaluate(({ w, x }) => {
        const found = [];
        for (const e of document.querySelectorAll('h1,p')) if (e.getBoundingClientRect().right > w - x / 2) found.push(`はみ出し ${e.textContent}`);
        for (const im of document.images) if (!im.naturalWidth) found.push(`画像なし ${im.src}`);
        return found;
      }, d);
      const name = `${String(i + 1).padStart(2, '0')}.png`;
      await p.screenshot({ path: path.join(dir, name) });
      fs.unlinkSync(tmp);
      console.log(set, lang, name, problems.length ? problems.join(' / ') : 'OK');
      bad += problems.length;
    }
  })));
  await browser.close();
  if (bad) process.exit(1);
})();
