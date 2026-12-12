// 日本時間（UTC+9、夏時間なし）への変換。端末の時刻帯の設定には左右されない。
const JST_OFFSET_MS = 9 * 3600_000;
const WEEK = ['日', '月', '火', '水', '木', '金', '土'];

export type JstParts = { y: number; mo: number; d: number; wd: string; h: number; mi: number; s: number };

export function toJst(unixMs: number): JstParts {
  const d = new Date(Math.floor(unixMs) + JST_OFFSET_MS);
  return {
    y: d.getUTCFullYear(),
    mo: d.getUTCMonth() + 1,
    d: d.getUTCDate(),
    wd: WEEK[d.getUTCDay()]!,
    h: d.getUTCHours(),
    mi: d.getUTCMinutes(),
    s: d.getUTCSeconds(),
  };
}

export const pad2 = (n: number): string => String(n).padStart(2, '0');

export const dateLabel = (p: JstParts): string => `${p.y}年${p.mo}月${p.d}日（${p.wd}）`;

export const hms = (p: JstParts): string => `${pad2(p.h)}:${pad2(p.mi)}:${pad2(p.s)}`;

/** 誤差の表し方：1秒未満はミリ秒、それ以上は秒（小数1桁） */
export function errorLabel(ms: number): string {
  if (ms < 1000) return `±${Math.max(1, Math.round(ms))}ミリ秒`;
  return `±${(ms / 1000).toFixed(1)}秒`;
}

/** 経過時間の表し方 */
export function sinceLabel(ms: number): string {
  const m = Math.floor(ms / 60_000);
  if (m < 60) return `${m}分`;
  const h = Math.floor(m / 60);
  return `${h}時間${m % 60 ? `${m % 60}分` : ''}`;
}
