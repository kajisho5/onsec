/** 正式な住所。以前の住所（*.workers.dev）で文書のページを開いた人を、ここへ送る */
const SITE_HOST = 'onsec.seventh-well.com';

/**
 * 以前の住所で開かれた紹介・ポリシー・サポートのページの、正式な住所での行き先。送らないときは null。
 * 時計の画面と /api/time は送らない（配布済みのアプリと、ホーム画面に置いた人が以前の住所のまま使っているため）
 */
export function pageRedirect(requestUrl: string): string | null {
  const url = new URL(requestUrl);
  if (!url.hostname.endsWith('.workers.dev')) return null;
  if (!/^\/(en\/)?(about|privacy|support)(\/|$)/.test(url.pathname)) return null;
  url.protocol = 'https:';
  url.host = SITE_HOST;
  return url.href;
}
