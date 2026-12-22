// onsec の Worker：/api/time で今の時刻を返す。それ以外は静的ファイル（画面）を返す。
import { Hono } from 'hono';
import { pageRedirect } from './redirect';

type Env = { ASSETS: Fetcher };
const app = new Hono<{ Bindings: Env }>();

app.get('/api/time', (c) => {
  // Workers の Date.now() はリクエストが届いた時点の時刻（処理中は進まない）
  const t = Date.now();
  return c.json({ t }, 200, {
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
    // iPhone アプリは画面のファイルを同梱して onsec://app/ から開くため、別の住所からの問い合わせを許す。
    // 返すのは今の時刻だけで、Cookie なども使わないので、どこからでもよい
    'Access-Control-Allow-Origin': '*',
  });
});

app.all('/api/*', (c) => c.json({ error: 'not found' }, 404, { 'Cache-Control': 'no-store' }));

app.all('*', async (c) => {
  const to = pageRedirect(c.req.url);
  return to ? c.redirect(to, 301) : c.env.ASSETS.fetch(c.req.raw);
});

export default app;
