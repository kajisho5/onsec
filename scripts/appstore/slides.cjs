// App Store に載せる iPhone の画像（見出しつき、1320×2868）を作る。
// 中の画面は docs/appstore/screenshots の本物の画面写真。見出しを足して docs/appstore/slides/<言語>/ に書き出す。
// 使い方：node scripts/appstore/slides.cjs
const { chromium } = require('playwright');
const path = require('path');
const fs = require('fs');

const root = path.resolve(__dirname, '../..');
const url = (p) => 'file://' + path.join(root, p);
const shot = (lang, name) => url(`docs/appstore/screenshots/${lang === 'en' ? 'en/' : ''}iphone/${name}.png`);
// スタジオ表示はシミュレーターで撮った画面（数字だけなので、どの言語でも同じ画像）
const studio = url('docs/appstore/screenshots/iphone/07-studio-ring.png');

// 1〜3枚目の大きな数字は、中の画面写真の時刻（19:46:05）と同じ
const slides = [
  { kind: 'digit', digit: '19', colon: true, img: '01-standard',
    ja: ['現場のための、<br>時計。', 'イベント、舞台、配信、収録に。'],
    en: ['A clock for<br>live production.', 'Events, stage, streaming, recording.'] },
  { kind: 'digit', digit: '46', colon: true, img: '02-analog',
    ja: ['デジタルも、<br>アナログも。', 'アナログの文字盤は15種。'],
    en: ['Digital<br>and analog.', '15 analog dials.'] },
  { kind: 'digit', digit: '05', accent: true, img: '03-aurora',
    ja: ['秒まで、<br>合っている。', '時刻サーバーに合わせ、誤差もミリ秒で出す。'],
    en: ['Accurate<br>to the second.', 'Synced to a time server. Shows its error in milliseconds.'] },
  { kind: 'pair', imgs: ['04-panel', studio],
    ja: ['見た目は、<br>自由に。', 'テンプレート20、書体47、背景の動き20。<br>放送局風のスタジオ表示も。'],
    en: ['Make it<br>yours.', '20 templates, 47 fonts, 20 animated backgrounds, and a studio display.'] },
  { kind: 'tall', img: '05-seg',
    ja: ['広告なし。<br>データも<br>集めない。', 'アカウントなし。買い切り。'],
    en: ['No ads.<br>No data<br>collected.', 'No account. One-time purchase.'] },
];

function html(s, lang) {
  const [head, sub] = s[lang];
  const src = (i) => (i.startsWith('file:') ? i : shot(lang, i));
  const frame = (i, cls = '') => `<div class="ph ${cls}"><img src="${src(i)}"></div>`;
  let body;
  if (s.kind === 'digit') {
    body = `<div class="num${s.accent ? ' acc' : ''}">${s.digit}${s.colon ? '<i>:</i>' : ''}</div>
      <h1>${head}</h1><p>${sub}</p>${frame(s.img)}`;
  } else if (s.kind === 'pair') {
    body = `<h1>${head}</h1><p>${sub}</p>${frame(s.imgs[0])}${frame(s.imgs[1], 'second')}`;
  } else {
    body = `<h1>${head}</h1><p>${sub}</p>${frame(s.img, 'tall')}`;
  }
  return `<!doctype html><html lang="${lang}"><meta charset="utf-8">
<link rel="stylesheet" href="${url('node_modules/@fontsource-variable/inter/wght.css')}">
<link rel="stylesheet" href="${url('node_modules/@fontsource-variable/noto-sans-jp/wght.css')}">
<style>
*{box-sizing:border-box}
html,body{margin:0;width:440px;height:956px;background:#0B0C0D;color:#EDEAE3;overflow:hidden}
body{font-family:"Inter Variable","Noto Sans JP Variable",sans-serif;display:flex;flex-direction:column;align-items:center;justify-content:center;padding:0 24px}
.num{font-family:"Inter Variable";font-weight:700;font-size:250px;line-height:1;letter-spacing:-.04em;font-variant-numeric:tabular-nums;white-space:nowrap;margin-bottom:30px}
.num i{font-style:normal;font-weight:500;color:#8A8D91}
.num.acc{color:#FF5A1F}
h1{font-size:${lang === 'en' ? 44 : 46}px;font-weight:800;line-height:1.28;letter-spacing:.01em;margin:0;text-align:center}
p{font-size:18px;line-height:1.6;color:#A4A7AB;margin:16px 0 0;text-align:center}
.ph{width:392px;margin-top:44px;border:3px solid #3A3D41;border-radius:22px;overflow:hidden;background:#000;line-height:0}
.ph.second{margin-top:22px}
.ph.tall{width:250px;border-radius:30px}
.ph img{width:100%;display:block}
</style><body>${body}</body></html>`;
}

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 440, height: 956 }, deviceScaleFactor: 3 });
  let bad = 0;
  for (const lang of ['ja', 'en']) {
    const dir = path.join(root, 'docs/appstore/slides', lang);
    fs.mkdirSync(dir, { recursive: true });
    for (const [i, s] of slides.entries()) {
      const tmp = path.join(dir, `.slide.html`);
      fs.writeFileSync(tmp, html(s, lang));
      await page.goto('file://' + tmp);
      await page.evaluate(() => document.fonts.ready);
      await page.waitForTimeout(300);
      // はみ出しと、読み込めなかった画像を調べる
      const problems = await page.evaluate(() => {
        const out = [];
        for (const e of document.querySelectorAll('.num,h1,p,.ph')) {
          const r = e.getBoundingClientRect();
          if (r.left < 12 || r.right > 428 || r.top < 30 || r.bottom > 926) out.push(`はみ出し ${e.className || e.tagName} ${Math.round(r.left)},${Math.round(r.top)},${Math.round(r.right)},${Math.round(r.bottom)}`);
          if ((e.tagName === 'H1' || e.tagName === 'P') && e.scrollWidth > e.clientWidth + 1) out.push(`横にあふれ ${e.tagName}`);
        }
        for (const im of document.images) if (!im.naturalWidth) out.push(`画像なし ${im.src}`);
        return out;
      });
      const name = `${String(i + 1).padStart(2, '0')}.png`;
      await page.screenshot({ path: path.join(dir, name) });
      fs.unlinkSync(tmp);
      console.log(lang, name, problems.length ? problems.join(' / ') : 'OK');
      bad += problems.length;
    }
  }
  await browser.close();
  if (bad) process.exit(1);
})();
