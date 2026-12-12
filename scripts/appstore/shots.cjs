// App Store の画面写真：アプリに同梱しているのと同じ画面（dist）を、端末の大きさそのままで撮る。
// アプリ側の窓口（向き・電池・フロート表示）は、アプリの中と同じボタンが出るように置き換える。
// 使い方：npm run build のあと npx wrangler dev --port 8787 を動かし、
//   node scripts/appstore/shots.cjs '[{"dev":"iphone","orient":"landscape","look":"standard","tap":true,"out":"a.png"}]'
// look は ios/screenshots/appearances.json の名前か {"base": 名前, "patch": {...}}。tap で日付などを出し、panel で見た目の設定を開く
const { chromium } = require('playwright');
const fs = require('fs');
const looks = JSON.parse(fs.readFileSync(require('path').resolve(__dirname, '../../ios/screenshots/appearances.json'), 'utf8'));
const DEV = {
  iphone: { portrait: { width: 440, height: 956 }, scale: 3 },
  ipad: { portrait: { width: 1032, height: 1376 }, scale: 2 },
};
// 言語ごとの写真。どちらも現地の 19:46:01 ごろを写す（日本語は日本時間、英語はニューヨーク時間）
const LANGS = {
  ja: { locale: 'ja-JP', timezoneId: 'Asia/Tokyo', target: Date.parse('2026-12-12T10:46:01.300Z'), look: '見た目' },
  en: { locale: 'en-US', timezoneId: 'America/New_York', target: Date.parse('2026-12-13T00:46:01.300Z'), look: 'Appearance' },
};
async function shot(b, { dev, orient, look, tap, panel, out, lang = 'ja', wait = 4500, battery = 0.82 }) {
  const L = LANGS[lang];
  const d = DEV[dev];
  const vp = orient === 'portrait' ? d.portrait : { width: d.portrait.height, height: d.portrait.width };
  const ctx = await b.newContext({ viewport: vp, deviceScaleFactor: d.scale, isMobile: true, hasTouch: true, locale: L.locale, timezoneId: L.timezoneId });
  const offset = L.target - Date.now();
  // 回線の行き来を 24 ミリ秒にする（現実に近い誤差 ±12 ミリ秒が出る）。時刻は行き来の真ん中で決める
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  await ctx.route('**/api/time**', async (r) => {
    await sleep(12);
    const t = Date.now() + offset;
    await sleep(12);
    await r.fulfill({ status: 200, contentType: 'application/json', headers: { 'Cache-Control': 'no-store' }, body: JSON.stringify({ t }) });
  });
  await ctx.addInitScript(([a, orient, battery]) => {
    localStorage.setItem('onsec.appearance.v1', JSON.stringify(a));
    // アプリ側の窓口（向き・電池）。アプリの中と同じボタンが出るようにする
    const h = (fn) => ({ postMessage: async (m) => fn(m) });
    window.webkit = { messageHandlers: {
      onsecOrientation: h((m) => (m.action === 'set' ? m.value : orient)),
      onsecBattery: h(() => ({ level: battery, state: 'unplugged' })),
      onsecFloat: h(() => 'closed'),
    } };
  }, [look, orient, battery]);
  const p = await ctx.newPage();
  const errs = [];
  p.on('pageerror', (e) => errs.push(String(e)));
  p.on('console', (m) => m.type() === 'error' && errs.push(m.text()));
  await p.goto('http://127.0.0.1:8787/');
  await p.waitForTimeout(wait);
  if (tap || panel) { await p.mouse.click(vp.width / 2, vp.height / 2); await p.waitForTimeout(500); }
  if (panel) { await p.getByRole('button', { name: L.look }).click(); await p.waitForTimeout(1200); }
  // 撮影用の機械は描画が遅く、「動きが重いため…」のお知らせが出ることがある。端末では出ないので、写真からは外す
  await p.evaluate(() => document.querySelectorAll('.fx-note').forEach((n) => (n.hidden = true)));
  await p.screenshot({ path: out });
  const status = await p.evaluate(() => document.querySelector('.clock-status')?.textContent ?? '');
  await ctx.close();
  return { out, errs, status };
}
module.exports = { shot, looks };
if (require.main === module) {
  (async () => {
    const b = await chromium.launch({ args: ['--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
    // 引数は撮る物の一覧（JSON）か、その JSON ファイルの場所
    const arg = process.argv[2];
    const plan = JSON.parse(arg.trim().startsWith('[') ? arg : fs.readFileSync(arg, 'utf8'));
    for (const s of plan) {
      const look = typeof s.look === 'string' ? looks[s.look] : { ...looks[s.look.base], ...s.look.patch };
      console.log(JSON.stringify(await shot(b, { ...s, look })));
    }
    await b.close();
  })();
}
