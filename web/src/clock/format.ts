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

/** 時刻の表し方。24時間、12時間（AM/PM）、12時間（午前/午後） */
export type HourFormat = 'h24' | 'h12en' | 'h12ja';

/**
 * 時の数字と、前に付ける AM/PM・午前/午後。
 * - AM/PM：正午は 12 PM、午前0時は 12 AM（英語の慣習）
 * - 午前/午後：正午は 午後0、午前0時は 午前0（日本の慣習。12 ではなく 0）
 * 12時間表示では時の先頭の0をつけない。
 */
export function hourParts(h: number, f: HourFormat): { hour: string; period: string } {
  if (f === 'h24') return { hour: pad2(h), period: '' };
  const pm = h >= 12;
  if (f === 'h12en') return { hour: String(h % 12 || 12), period: pm ? 'PM' : 'AM' };
  return { hour: String(h % 12), period: pm ? '午後' : '午前' };
}

/** 時:分:秒 を、選んだ表し方で（同期の時刻の表示など、小さな文字用） */
export function timeLabel(p: JstParts, f: HourFormat): string {
  const { hour, period } = hourParts(p.h, f);
  const t = `${hour}:${pad2(p.mi)}:${pad2(p.s)}`;
  if (!period) return t;
  return f === 'h12ja' ? `${period}${t}` : `${t} ${period}`;
}
