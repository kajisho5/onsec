// どこで開かれているか。iPhone アプリは画面のファイルを同梱し、onsec://app/ という住所で開く（ios/App/BundledWebHandler.swift）。
export const SITE_ORIGIN = 'https://onsec.kajisho5.workers.dev';

export const inApp = (loc: Pick<Location, 'protocol'> = globalThis.location) => loc.protocol === 'onsec:';

/** 時刻の問い合わせ先。アプリの中ではサイトの住所をそのまま使う（同梱のファイルには時刻サーバーがないため） */
export const timeUrl = (loc: Pick<Location, 'protocol'> = globalThis.location) =>
  inApp(loc) ? `${SITE_ORIGIN}/api/time` : '/api/time';

/** 紹介・ポリシー・サポートのページ。アプリの中からは Safari で開く */
export const pageUrl = (path: '/privacy/' | '/support/' | '/about/', lang: 'ja' | 'en' = 'ja') =>
  `${SITE_ORIGIN}${lang === 'en' ? '/en' : ''}${path}`;
