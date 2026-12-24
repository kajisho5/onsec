import { existsSync, readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { headTags, PAGES, SITE } from '../meta';

const web = new URL('../', import.meta.url);
const read = (path: string) => readFileSync(new URL(path, web), 'utf8');
const files = PAGES.flatMap((p) => [`${p}/index.html`, `en/${p}/index.html`]);
const tagsOf = (file: string) => headTags(`/${file}`, read(file));
const find = (file: string, key: string, value: string) => tagsOf(file).filter((t) => t.attrs?.[key] === value);

describe('検索と共有のための情報', () => {
  it.each(files)('%s に、正規アドレスと日英の対応が入る', (file) => {
    const url = `${SITE}/${file.replace('index.html', '')}`;
    expect(find(file, 'rel', 'canonical').map((t) => t.attrs?.href)).toEqual([url]);
    const langs = Object.fromEntries(find(file, 'rel', 'alternate').map((t) => [t.attrs?.hreflang, t.attrs?.href]));
    expect(Object.keys(langs)).toEqual(['ja', 'en', 'x-default']);
    expect(langs[file.startsWith('en/') ? 'en' : 'ja']).toBe(url);
  });

  it.each(files)('%s の共有の題名・説明・画像が空でなく、画像がある', (file) => {
    for (const p of ['title', 'description', 'image']) expect(find(file, 'property', `og:${p}`)[0]?.attrs?.content).toBeTruthy();
    const image = String(find(file, 'property', 'og:image')[0]?.attrs?.content);
    expect(existsSync(new URL(`public${new URL(image).pathname}`, web))).toBe(true);
  });

  it('時計の画面と「見つかりません」のページには足さない', () => {
    for (const file of ['index.html', '404.html', 'en/404.html']) expect(tagsOf(file)).toEqual([]);
  });

  it('アプリの情報は紹介ページだけに入り、画像がすべてある', () => {
    const ld = files.filter((f) => find(f, 'type', 'application/ld+json').length);
    expect(ld).toEqual(['about/index.html', 'en/about/index.html']);
    const app = JSON.parse(String(find('about/index.html', 'type', 'application/ld+json')[0]?.children));
    for (const url of [app.image, ...app.screenshot]) expect(existsSync(new URL(`public${new URL(url).pathname}`, web))).toBe(true);
  });

  it('sitemap.xml に、時計と全部のページが載っている', () => {
    const listed = [...read('public/sitemap.xml').matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => m[1]).sort();
    expect(listed).toEqual([`${SITE}/`, ...files.map((f) => `${SITE}/${f.replace('index.html', '')}`)].sort());
  });
});
