import { describe, expect, it } from 'vitest';
import {
  DEFAULT,
  contrastRatio,
  dimmedLuminance,
  effectPeakRgb,
  fontFamily,
  hexToRgb,
  luminance,
  sanitize,
} from './appearance';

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
    expect(sanitize({ digit: 'red', weight: 5000, font: { kind: 'bundled', name: 'Comic' }, transition: 'spin' })).toEqual({
      ...DEFAULT,
      transition: 'instant',
    });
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

describe('エフェクトと切り替わりの設定', () => {
  it('項目がない古い設定は「エフェクトなし、瞬時」で読み込む', () => {
    const { effect, transition, ...old } = DEFAULT;
    void effect;
    void transition;
    const a = sanitize(old);
    expect(a.effect.id).toBe('none');
    expect(a.transition).toBe('instant');
  });
  it('はじめて使う人は「スライド」', () => {
    expect(DEFAULT.transition).toBe('slide');
  });
  it('範囲外の値は範囲に収め、知らない種類は「なし」にする', () => {
    const a = sanitize({ ...DEFAULT, effect: { id: 'fire', strength: 3, speed: 0, particles: 7, color: 'x' } });
    expect(a.effect).toEqual({ ...DEFAULT.effect, id: 'none', strength: 1, speed: 0.25 });
    const b = sanitize({ ...DEFAULT, effect: { ...DEFAULT.effect, id: 'galaxy', particles: 50000, color: '#112233' } });
    expect(b.effect.id).toBe('galaxy');
    expect(b.effect.particles).toBe(50000);
    expect(b.effect.color).toBe('#112233');
  });
  it('いちばん明るい所は、背景から指定色へ「0.5 × 強さ」だけ寄る', () => {
    expect(effectPeakRgb([0, 0, 0], [200, 100, 50], 1)).toEqual([100, 50, 25]);
    expect(effectPeakRgb([0, 0, 0], [200, 100, 50], 0)).toEqual([0, 0, 0]);
  });
});
