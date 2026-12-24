// 紹介・プライバシーポリシー・サポートのページに、検索と共有のための情報を足す（組み立てのときに <head> へ入れる）。
// 時計の画面（/）と「見つかりません」のページには足さない。
import type { HtmlTagDescriptor, Plugin } from 'vite';

export const SITE = 'https://onsec.seventh-well.com';
const STORE_ID = '6846366567';

/** 日本語（/about/ など）と英語（/en/about/ など）の両方があるページ */
export const PAGES = ['about', 'privacy', 'support'] as const;

const pick = (html: string, re: RegExp) => re.exec(html)?.[1] ?? '';

/** ページのファイル（/about/index.html など）と中身から、足すタグを作る */
export function headTags(file: string, html: string): HtmlTagDescriptor[] {
  const m = /^\/?(en\/)?(\w+)\/index\.html$/.exec(file);
  const page = PAGES.find((p) => p === m?.[2]);
  if (!page) return [];

  const ja = !m?.[1];
  const title = pick(html, /<title>([^<]*)<\/title>/);
  const description = pick(html, /<meta name="description" content="([^"]*)">/);
  const at = { ja: `${SITE}/${page}/`, en: `${SITE}/en/${page}/` };
  const url = ja ? at.ja : at.en;
  const image = `${SITE}/og/${ja ? 'ja' : 'en'}.png`;

  const link = (attrs: Record<string, string>): HtmlTagDescriptor => ({ tag: 'link', attrs, injectTo: 'head' });
  const meta = (attrs: Record<string, string>): HtmlTagDescriptor => ({ tag: 'meta', attrs, injectTo: 'head' });
  const og = (property: string, content: string) => meta({ property: `og:${property}`, content });

  const tags = [
    link({ rel: 'canonical', href: url }),
    link({ rel: 'alternate', hreflang: 'ja', href: at.ja }),
    link({ rel: 'alternate', hreflang: 'en', href: at.en }),
    link({ rel: 'alternate', hreflang: 'x-default', href: at.en }),
    meta({ name: 'apple-itunes-app', content: `app-id=${STORE_ID}` }),
    og('type', 'website'),
    og('site_name', 'onsec'),
    og('locale', ja ? 'ja_JP' : 'en_US'),
    og('title', title),
    og('description', description),
    og('url', url),
    og('image', image),
    og('image:width', '1200'),
    og('image:height', '630'),
    og('image:alt', title),
    meta({ name: 'twitter:card', content: 'summary_large_image' }),
  ];
  if (page === 'about') {
    tags.push({
      tag: 'script',
      attrs: { type: 'application/ld+json' },
      injectTo: 'head',
      children: JSON.stringify({
        '@context': 'https://schema.org',
        '@type': 'SoftwareApplication',
        name: 'onsec',
        url,
        description,
        image: `${SITE}/icon-512.png`,
        screenshot: ['std', 'neon', 'highvis'].map((n) => `${SITE}/lp/${n}.webp`),
        applicationCategory: 'UtilitiesApplication',
        operatingSystem: 'iOS 18, iPadOS 18',
        inLanguage: ['ja', 'en'],
        installUrl: `https://apps.apple.com/app/id${STORE_ID}`,
        publisher: { '@type': 'Organization', name: 'SEVENTHWELL', url: 'https://seventh-well.com/' },
      }),
    });
  }
  return tags;
}

export const pageMeta = (): Plugin => ({
  name: 'page-meta',
  transformIndexHtml: (html, ctx) => headTags(ctx.path, html),
});
