import { describe, expect, it } from 'vitest';
import { inApp, pageUrl, timeUrl } from './env';

describe('開かれている場所', () => {
  it('ブラウザでは同じ住所の /api/time に問い合わせる', () => {
    expect(inApp({ protocol: 'https:' })).toBe(false);
    expect(timeUrl({ protocol: 'https:' })).toBe('/api/time');
  });
  it('アプリの中ではサイトの /api/time に問い合わせる', () => {
    expect(inApp({ protocol: 'onsec:' })).toBe(true);
    expect(timeUrl({ protocol: 'onsec:' })).toBe('https://onsec.kajisho5.workers.dev/api/time');
  });
  it('ページの住所', () => {
    expect(pageUrl('/privacy/')).toBe('https://onsec.kajisho5.workers.dev/privacy/');
    expect(pageUrl('/support/', 'en')).toBe('https://onsec.kajisho5.workers.dev/en/support/');
  });
});
