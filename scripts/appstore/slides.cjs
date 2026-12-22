// App Store に載せる画像（iPhone 1320×2868、iPad 2064×2752）を作る。アプリの画面がそのまま1枚になり、見出しを重ねる。
// 画面はシミュレーターで撮った本物（.github/workflows/store-shots.yml → docs/appstore/captures/<iphone|ipad>/）。
// 数字が見出しに重なる見た目だけ、画面を縮めたり下げたりする（余った縁は、画面の端の色を伸ばしてつなげる）。
// 使い方：node scripts/appstore/slides.cjs（画面写真の場所を変えるときは、その場所を渡す）
const { chromium } = require('playwright');
const path = require('path');
const fs = require('fs');

const root = path.resolve(__dirname, '../..');
const caps = path.resolve(process.argv[2] || path.join(root, 'docs/appstore/captures'));
const url = (p) => 'file://' + p;

const DEV = {
  iphone: { w: 440, h: 956, scale: 3, x: 32, top: 64, bottom: 56, h1: { ja: 62, en: 56 }, p: 23, br: '<br>' },
  ipad: { w: 1032, h: 1376, scale: 2, x: 72, top: 72, bottom: 72, h1: { ja: 84, en: 76 }, p: 34, br: ' ' },
};
// fit：[縮める割合, 下げる量（画面の高さに対する割合）]
const slides = [
  { img: 'high-vis', bg: '#FFC400', fg: '#14110A', fit: { iphone: [0.84, 0.034], ipad: [0.8, 0.04] },
    ja: ['秒まで、|正確。', '時刻サーバーに合わせる<br>現場のための時計'],
    en: ['Accurate to|the second.', 'A clock for live production,<br>synced to a time server'] },
  { img: 'standard', bg: '#0B0C0D', fg: '#EDEAE3', fit: { ipad: [0.88, 0.04] },
    ja: ['遠くからでも、|読める。', '画面いっぱいの数字'],
    en: ['Readable|from afar.', 'Digits that fill the screen'] },
  { img: 'aurora', bg: '#03100D', fg: '#EFFBF6', fit: { ipad: [0.86, 0.04] },
    ja: ['背景が、|動く。', '動く背景は20種類'],
    en: ['Backgrounds|that move.', '20 animated backgrounds'] },
  { img: 'analog-steel', bg: '#0B0C0D', fg: '#EDEAE3', fit: { ipad: [0.88, 0.04] },
    ja: ['アナログも、|選べる。', '文字盤は15種類'],
    en: ['Go analog,|too.', '15 dials'] },
  { img: 'neon', bg: '#07070A', fg: '#FFFFFF', fit: { ipad: [0.86, 0.03] },
    ja: ['見た目は、|自由に。', 'テンプレート20・書体47<br>広告なし、データも集めない'],
    en: ['Make it|yours.', '20 templates, 47 fonts<br>No ads. No data collected.'] },
];

function html(s, lang, dev) {
  const d = DEV[dev];
  const [head, sub] = s[lang];
  const [k, dy] = (s.fit || {})[dev] || [1, 0];
  const src = url(path.join(caps, dev, s.img + '.png'));
  const mx = Math.round(((1 - k) / 2) * d.w), my = ((1 - k) / 2) * d.h;
  const m = [Math.round(my + dy * d.h), mx, Math.max(0, Math.round(my - dy * d.h)), mx]; // 上・右・下・左の余り
  return `<!doctype html><html lang="${lang}"><meta charset="utf-8">
<link rel="stylesheet" href="${url(root)}/node_modules/@fontsource-variable/inter/wght.css">
<link rel="stylesheet" href="${url(root)}/node_modules/@fontsource-variable/noto-sans-jp/wght.css">
<style>
*{box-sizing:border-box;margin:0}
html,body{width:${d.w}px;height:${d.h}px;overflow:hidden;background:${s.bg};color:${s.fg}}
body{position:relative;font-family:"Inter Variable","Noto Sans JP Variable",sans-serif;font-feature-settings:"palt"}
img{display:none}
.scr{position:absolute;inset:0;border-style:solid;border-width:${m.join('px ')}px;border-image:url("${src}") 3 fill / ${m.join('px ')}px stretch}
h1,p{position:absolute;left:${d.x}px;white-space:nowrap}
h1{top:${d.top}px;font-size:${d.h1[lang]}px;font-weight:900;line-height:1.18;letter-spacing:-.02em}
p{bottom:${d.bottom}px;font-size:${d.p}px;font-weight:600;line-height:1.5}
</style><body><img src="${src}"><div class="scr"></div><h1>${head.replace('|', lang === 'ja' && dev === 'ipad' ? '' : d.br)}</h1><p>${sub}</p></body></html>`;
}

(async () => {
  const browser = await chromium.launch();
  let bad = 0;
  await Promise.all(Object.keys(DEV).flatMap((dev) => ['ja', 'en'].map(async (lang) => {
    const d = DEV[dev];
    const page = await browser.newPage({ viewport: { width: d.w, height: d.h }, deviceScaleFactor: d.scale });
    const dir = path.join(root, 'docs/appstore/slides', lang, dev);
    fs.mkdirSync(dir, { recursive: true });
    for (const [i, s] of slides.entries()) {
      const tmp = path.join(dir, '.slide.html');
      fs.writeFileSync(tmp, html(s, lang, dev));
      await page.goto(url(tmp));
      await page.evaluate(() => document.fonts.ready);
      await page.waitForTimeout(200);
      // はみ出しと、読み込めなかった画像を調べる
      const problems = await page.evaluate(({ w, x }) => {
        const out = [];
        for (const e of document.querySelectorAll('h1,p')) if (e.getBoundingClientRect().right > w - x / 2) out.push(`はみ出し ${e.textContent}`);
        for (const im of document.images) if (!im.naturalWidth) out.push(`画像なし ${im.src}`);
        return out;
      }, d);
      const name = `${String(i + 1).padStart(2, '0')}.png`;
      await page.screenshot({ path: path.join(dir, name) });
      fs.unlinkSync(tmp);
      console.log(dev, lang, name, problems.length ? problems.join(' / ') : 'OK');
      bad += problems.length;
    }
  })));
  await browser.close();
  if (bad) process.exit(1);
})();
