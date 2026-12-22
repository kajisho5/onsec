import { describe, expect, it } from 'vitest';
import { pageRedirect } from './redirect';

const OLD = 'https://onsec.example.workers.dev';

describe('以前の住所で開かれたとき', () => {
  it('文書のページは正式な住所へ送る', () => {
    expect(pageRedirect(`${OLD}/privacy/`)).toBe('https://onsec.seventh-well.com/privacy/');
    expect(pageRedirect(`${OLD}/en/support/?a=1`)).toBe('https://onsec.seventh-well.com/en/support/?a=1');
    expect(pageRedirect(`${OLD}/about`)).toBe('https://onsec.seventh-well.com/about');
  });
  it('時計の画面と時刻の問い合わせは送らない', () => {
    expect(pageRedirect(`${OLD}/`)).toBeNull();
    expect(pageRedirect(`${OLD}/api/time`)).toBeNull();
    expect(pageRedirect(`${OLD}/aboutness`)).toBeNull();
  });
  it('正式な住所と手元の確認では送らない', () => {
    expect(pageRedirect('https://onsec.seventh-well.com/privacy/')).toBeNull();
    expect(pageRedirect('http://localhost:8787/privacy/')).toBeNull();
  });
});
