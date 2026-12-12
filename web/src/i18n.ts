// 画面の言葉。iPhone（ブラウザ）の言語が日本語なら日本語、それ以外は英語で出す。
// 言葉は使う所に「日本語, 英語」の組で書く（L('閉じる', 'Close')）。
export type Lang = 'ja' | 'en';

export function detectLang(nav: Pick<Navigator, 'language' | 'languages'> | undefined): Lang {
  const first = (nav?.languages?.[0] ?? nav?.language ?? 'ja').toLowerCase();
  return first.startsWith('ja') ? 'ja' : 'en';
}

export const LANG: Lang = detectLang(globalThis.navigator);

export const L = (ja: string, en: string): string => (LANG === 'ja' ? ja : en);
