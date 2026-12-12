// 時計に出す時刻の地域。初期は「この端末の地域」（iPhone の設定の地域）。日本時間などに決めておくこともできる。
// 見た目の設定とは別に保存する（テンプレートや保存枠を切り替えても変わらない）。
import { LANG, type Lang } from './i18n';

export type ZoneChoice = 'device' | string;

const KEY = 'onsec.timeZone.v1';

export const deviceZone = (): string => Intl.DateTimeFormat().resolvedOptions().timeZone || 'UTC';

export function isValidZone(z: string): boolean {
  try {
    new Intl.DateTimeFormat('en', { timeZone: z });
    return true;
  } catch {
    return false;
  }
}

export function loadZone(): ZoneChoice {
  const v = localStorage.getItem(KEY);
  return v && v !== 'device' && isValidZone(v) ? v : 'device';
}

export function saveZone(z: ZoneChoice): void {
  if (z !== 'device' && !isValidZone(z)) throw new Error(`知らない時刻の地域です: ${z}`);
  localStorage.setItem(KEY, z);
}

/** 実際に使う地域（IANA の名前） */
export const resolveZone = (z: ZoneChoice): string => (z === 'device' ? deviceZone() : z);

/** 地域の呼び名。日本時間はそのまま、ほかは端末の言葉での正式な呼び名（例：Pacific Standard Time） */
export function zoneLabel(zone: string, atMs: number, lang: Lang = LANG): string {
  const ja = lang === 'ja';
  if (zone === 'Asia/Tokyo') return ja ? '日本時間' : 'Japan Time';
  if (zone === 'UTC' || zone === 'Etc/UTC') return ja ? '協定世界時（UTC）' : 'UTC';
  const part = new Intl.DateTimeFormat(lang, { timeZone: zone, timeZoneName: 'long' })
    .formatToParts(atMs)
    .find((p) => p.type === 'timeZoneName');
  return part?.value ?? zone;
}

/** 選べる地域の一覧（ブラウザが知っているもの。知らないブラウザでは主な地域だけ） */
export function zoneList(): string[] {
  const all = (Intl as typeof Intl & { supportedValuesOf?: (k: string) => string[] }).supportedValuesOf?.('timeZone');
  return all && all.length ? all : ['Asia/Tokyo', 'UTC', 'America/New_York', 'America/Los_Angeles', 'Europe/London', 'Europe/Paris', 'Australia/Sydney'];
}

// 今の選択（画面のどこからでも読む。変えたら保存する）
let chosen: ZoneChoice | null = null;
export function currentChoice(): ZoneChoice {
  if (chosen === null) chosen = typeof localStorage === 'undefined' ? 'device' : loadZone();
  return chosen;
}
export const currentZone = (): string => resolveZone(currentChoice());
export function setChoice(z: ZoneChoice): void {
  saveZone(z);
  chosen = z;
}
