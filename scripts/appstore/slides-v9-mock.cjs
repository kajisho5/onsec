// App Store の画面写真の見本3案（docs/design/v9）。使い方：node scripts/appstore/slides-v9-mock.cjs <画面写真のフォルダ>
const { chromium } = require('playwright');
const path = require('path'), fs = require('fs');
const root = path.resolve(__dirname, '../..'), cap = path.resolve(process.argv[2]);
const out = path.join(root, 'docs/design/v9');
const f = (p) => 'file://' + p, img = (n) => f(path.join(cap, n + '.png'));
const head = `<meta charset="utf-8"><link rel="stylesheet" href="${f(root)}/node_modules/@fontsource-variable/inter/wght.css"><link rel="stylesheet" href="${f(root)}/node_modules/@fontsource-variable/noto-sans-jp/wght.css"><style>*{box-sizing:border-box;margin:0}body{font-family:"Inter Variable","Noto Sans JP Variable",sans-serif;background:#fff;padding:24px}h1{font-weight:900;line-height:1.18;letter-spacing:-.02em;font-feature-settings:"palt"}p{font-weight:600;line-height:1.5;font-feature-settings:"palt"}`;
// A：アプリの画面がそのまま1枚になる
const A = [
  ['p-high-vis', '#14110A', '秒まで、<br>合っている。', '時刻サーバーに合わせる<br>現場のための時計', 'transform:scale(.84) translateY(38px)', '#FFC400'],
  ['p-standard', '#EDEAE3', '遠くからでも、<br>読める。', '画面いっぱいの数字'],
  ['p-aurora', '#EFFBF6', '背景が、<br>動く。', '動く背景は20種類'],
  ['p-steel', '#EDEAE3', '針でも、<br>見せる。', 'アナログの文字盤は15種類'],
  ['p-neon', '#FFFFFF', '見た目は、<br>自由に。', 'テンプレート20・書体47<br>広告なし、データも集めない'],
];
const a = head + `body{display:flex;gap:16px;width:2312px}.s{width:440px;height:956px;position:relative;overflow:hidden;flex:none}.s img{position:absolute;inset:0;width:100%;height:100%}.s h1{position:absolute;left:32px;top:64px;font-size:62px}.s p{position:absolute;left:34px;bottom:56px;font-size:23px}</style>` +
  A.map(([i, c, h, p, t = '', bg = '#000']) => `<div class="s" style="color:${c};background:${bg}"><img style="${t}" src="${img(i)}"><h1>${h}</h1><p>${p}</p></div>`).join('');
// B：横に置いた本体が、となりの画像までつながる
const ph = (i, x, y, w, r, port) => `<div class="ph" style="left:${x}px;top:${y}px;width:${w}px;border-radius:${port ? w * .15 : w * .068}px;transform:rotate(${r}deg)"><img style="border-radius:${port ? w * .12 : w * .055}px" src="${img(i)}"></div>`;
const pano = ph('l-standard', 20, 470, 800, -9) + ph('p-steel', 938, 372, 312, 7, true) + ph('l-panel', 1348, 480, 752, -9);
const B = [['秒まで、<br>合っている。', '時刻サーバーに合わせる<br>現場のための時計'], ['遠くからでも、<br>読める。', '舞台、配信、収録、イベントに'], ['針でも、<br>見せる。', 'アナログの文字盤は15種類'], ['見た目は、<br>自由に。', 'テンプレート20、書体47'], ['広告なし。<br>買い切り。', 'データも集めない']];
const b = head + `body{display:flex;gap:16px;width:2312px}.s{width:440px;height:956px;position:relative;overflow:hidden;flex:none;background:#FF5A1F;color:#1A0E09}.pano{position:absolute;top:0;width:2200px;height:956px}.ph{position:absolute;background:#0a0a0a;padding:11px;box-shadow:0 0 0 2px #3b3b3d,0 34px 50px -18px rgba(70,16,0,.55)}.ph img{width:100%;display:block}.s h1{position:absolute;left:32px;top:64px;font-size:60px}.s p{position:absolute;left:34px;top:222px;font-size:22px}</style>` +
  B.map(([h, p], i) => `<div class="s"><div class="pano" style="left:${-440 * i}px">${pano}</div><h1>${h}</h1><p>${p}</p></div>`).join('');
// C：横長の1枚。検索結果で1枚だけ大きく出る
const C = [
  ['l-standard', '#EDEAE3', '#0B0C0D', '秒まで、<br>合っている。', '時刻サーバーに合わせる<br>現場のための時計'],
  ['l-ring', '#FF3B30', '#160302', 'スタジオの、<br>あの輪も。', 'ミリ秒まで出せる'],
  ['l-aurora', '#7FD6B8', '#03100D', '背景が、<br>動く。', '動く背景は20種類'],
  ['l-nixie', '#FF8A2A', '#120703', '見た目は、<br>自由に。', 'テンプレート20、書体47'],
];
const c = head + `body{display:grid;grid-template-columns:956px 956px;gap:16px;width:1976px}.s{width:956px;height:440px;position:relative;overflow:hidden}.s h1{position:absolute;left:44px;top:50px;font-size:50px}.s p{position:absolute;left:46px;bottom:46px;font-size:20px}.ph{position:absolute;left:330px;top:78px;width:600px;background:#0a0a0a;padding:11px;border-radius:42px}.ph img{width:100%;display:block;border-radius:32px}</style>` +
  C.map(([i, bg, fg, h, p]) => `<div class="s" style="background:${bg};color:${fg}"><h1>${h}</h1><p>${p}</p><div class="ph"><img src="${img(i)}"></div></div>`).join('');
(async () => {
  const br = await chromium.launch();
  await Promise.all([['a', a, 2312, 1004], ['b', b, 2312, 1004], ['c', c, 1976, 944]].map(async ([n, h, w, hh]) => {
    const t = path.join(out, `.${n}.html`); fs.writeFileSync(t, '<!doctype html><html lang="ja">' + h);
    const p = await br.newPage({ viewport: { width: w, height: hh } });
    await p.goto(f(t)); await p.evaluate(() => document.fonts.ready); await p.waitForTimeout(300);
    await p.screenshot({ path: path.join(out, `${n}.png`) }); fs.unlinkSync(t);
  }));
  await br.close();
})();
