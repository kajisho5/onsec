// 時刻を、選んだ地域（IANA の名前。例 Asia/Tokyo）の年月日・時分秒に分ける。夏時間も地域の決まりどおりに扱う。
import { L, LANG } from '../i18n';

const WEEK_JA = ['日', '月', '火', '水', '木', '金', '土'];
const WEEK_EN = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const MONTH_EN = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/** wd は曜日（0 が日曜） */
export type TimeParts = { y: number; mo: number; d: number; wd: number; h: number; mi: number; s: number };

const formatters = new Map<string, Intl.DateTimeFormat>();
function formatter(zone: string): Intl.DateTimeFormat {
  let f = formatters.get(zone);
  if (!f) {
    f = new Intl.DateTimeFormat('en-US', {
      timeZone: zone, hourCycle: 'h23', year: 'numeric', month: 'numeric', day: 'numeric',
      weekday: 'short', hour: 'numeric', minute: 'numeric', second: 'numeric',
    });
    formatters.set(zone, f);
  }
  return f;
}

// 同じ秒・同じ地域なら同じ結果（画面は1秒に何十回も描くので、毎回分けない）
let memo: { key: string; parts: TimeParts } | null = null;

export function toZoned(unixMs: number, zone: string): TimeParts {
  const sec = Math.floor(unixMs / 1000);
  const key = `${zone}|${sec}`;
  if (memo?.key === key) return memo.parts;
  const p: Record<string, string> = {};
  for (const x of formatter(zone).formatToParts(sec * 1000)) p[x.type] = x.value;
  const parts: TimeParts = {
    y: Number(p.year), mo: Number(p.month), d: Number(p.day), wd: WEEK_EN.indexOf(p.weekday ?? ''),
    h: Number(p.hour), mi: Number(p.minute), s: Number(p.second),
  };
  if (parts.wd < 0 || [parts.y, parts.mo, parts.d, parts.h, parts.mi, parts.s].some((n) => !Number.isFinite(n))) {
    throw new Error(`時刻を分けられませんでした（${zone}）`);
  }
  memo = { key, parts };
  return parts;
}

export const pad2 = (n: number): string => String(n).padStart(2, '0');

export const dateLabel = (p: TimeParts): string =>
  LANG === 'ja' ? `${p.y}年${p.mo}月${p.d}日（${WEEK_JA[p.wd]}）` : `${WEEK_EN[p.wd]}, ${MONTH_EN[p.mo - 1]} ${p.d}, ${p.y}`;

export const hms = (p: TimeParts): string => `${pad2(p.h)}:${pad2(p.mi)}:${pad2(p.s)}`;

/** 誤差の表し方：1秒未満はミリ秒、それ以上は秒（小数1桁） */
export function errorLabel(ms: number): string {
  if (ms < 1000) return `±${Math.max(1, Math.round(ms))}${L('ミリ秒', ' ms')}`;
  return `±${(ms / 1000).toFixed(1)}${L('秒', ' s')}`;
}

/** 経過時間の表し方 */
export function sinceLabel(ms: number): string {
  const m = Math.floor(ms / 60_000);
  if (m < 60) return L(`${m}分`, `${m} min`);
  const h = Math.floor(m / 60);
  return L(`${h}時間${m % 60 ? `${m % 60}分` : ''}`, `${h} h${m % 60 ? ` ${m % 60} min` : ''}`);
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
export function timeLabel(p: TimeParts, f: HourFormat): string {
  const { hour, period } = hourParts(p.h, f);
  const t = `${hour}:${pad2(p.mi)}:${pad2(p.s)}`;
  if (!period) return t;
  return f === 'h12ja' ? `${period}${t}` : `${t} ${period}`;
}
