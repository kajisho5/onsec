import { describe, expect, it } from 'vitest';
import { detectLang } from './i18n';

describe('i18n', () => {
  it('端末の言語が日本語なら日本語、それ以外は英語', () => {
    expect(detectLang({ language: 'ja-JP', languages: ['ja-JP', 'en-US'] })).toBe('ja');
    expect(detectLang({ language: 'en-US', languages: ['en-US', 'ja-JP'] })).toBe('en');
    expect(detectLang({ language: 'fr-FR', languages: [] })).toBe('en');
    expect(detectLang(undefined)).toBe('ja');
  });
});
