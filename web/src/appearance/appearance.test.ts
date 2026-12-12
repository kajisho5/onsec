import { describe, expect, it } from 'vitest';
import { DEFAULT, contrastRatio, dimmedLuminance, fontFamily, hexToRgb, luminance, sanitize } from './appearance';

describe('contrast', () => {
  it('白と黒は 21 : 1', () => {
    expect(contrastRatio(luminance(hexToRgb('#FFFFFF')), luminance(hexToRgb('#000000')))).toBeCloseTo(21);
  });
  it('見本の読みにくい組み合わせは 4.5 未満', () => {
    expect(contrastRatio(luminance(hexToRgb('#7F8C99')), luminance(hexToRgb('#3B4A5A')))).toBeCloseTo(2.64, 1);
  });
  it('画像に黒を重ねると暗くなる', () => {
    expect(dimmedLuminance([255, 255, 255], 0.5)).toBeLessThan(luminance([255, 255, 255]));
  });
});

describe('sanitize', () => {
  it('壊れた値は初期値で埋める', () => {
    expect(sanitize(null)).toEqual(DEFAULT);
    expect(sanitize({ digit: 'red', weight: 5000, font: { kind: 'bundled', name: 'Comic' } })).toEqual(DEFAULT);
  });
  it('正しい値はそのまま', () => {
    const a = sanitize({ ...DEFAULT, digit: '#112233', background: { kind: 'image', imageId: 'img-1', dim: 2 } });
    expect(a.digit).toBe('#112233');
    expect(a.background).toEqual({ kind: 'image', imageId: 'img-1', dim: 0.8 });
  });
  it('書体名の引用符は取り除く', () => {
    expect(fontFamily({ kind: 'local', family: 'A"B' })).toBe('"AB", "Inter Variable", sans-serif');
  });
});
