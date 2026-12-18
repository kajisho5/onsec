import { describe, expect, it } from 'vitest';
import {
  DEFAULT,
  TEMPLATES,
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
  it('どのテンプレートも、小さい文字の色は背景に対して 4.5 : 1 以上', () => {
    for (const t of TEMPLATES) {
      const r = contrastRatio(luminance(hexToRgb(t.value.sub)), luminance(hexToRgb(t.value.bgColor)));
      expect(r, t.id).toBeGreaterThanOrEqual(4.5);
    }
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

describe('テンプレートと書体', async () => {
  const { TEMPLATES, MIN_CONTRAST, effectPeakRgb: peak, fontDef } = await import('./appearance');
  const { FONTS } = await import('./fontCatalog');
  const ratio = (a: string, b: readonly [number, number, number]) => contrastRatio(luminance(hexToRgb(a)), luminance(b));

  it('書体は47種、id が重ならず、前からある4つの id が残っている', () => {
    expect(FONTS).toHaveLength(47);
    expect(new Set(FONTS.map((f) => f.id)).size).toBe(47);
    for (const id of ['Inter', 'JetBrains Mono', 'Noto Sans JP', 'DSEG7']) expect(fontDef(id)?.preloaded).toBe(true);
  });
  it('あとから読む書体は、どれも読み込むファイルを持つ', () => {
    for (const f of FONTS) if (!f.preloaded) expect(f.faces.length).toBeGreaterThan(0);
  });
  it('テンプレートは20個で、最初は「標準」＝初期値と同じ', () => {
    expect(TEMPLATES).toHaveLength(20);
    expect(new Set(TEMPLATES.map((t) => t.id)).size).toBe(20);
    expect(TEMPLATES[0]!.value).toEqual(DEFAULT);
  });
  it.each(TEMPLATES.map((t) => [t.label, t.value] as const))('%s：書体があり、保存しても同じ値で読み戻せる', (_, v) => {
    expect(v.font.kind === 'bundled' && fontDef(v.font.name)).toBeTruthy();
    expect(sanitize(JSON.parse(JSON.stringify(v)))).toEqual(v);
  });
  it.each(TEMPLATES.map((t) => [t.label, t.value] as const))('%s：数字・注意・未同期の色が背景から読める', (_, v) => {
    const bg = hexToRgb(v.bgColor);
    expect(ratio(v.digit, bg)).toBeGreaterThanOrEqual(MIN_CONTRAST);
    // エフェクトがいちばん明るく光った所の上でも読める（設定画面の ▲ が出ない）
    if (v.effect.id !== 'none') expect(ratio(v.digit, peak(bg, hexToRgb(v.effect.color ?? v.digit), v.effect.strength))).toBeGreaterThanOrEqual(MIN_CONTRAST);
    expect(ratio(v.warn, bg)).toBeGreaterThanOrEqual(3);
    expect(ratio(v.stop, bg)).toBeGreaterThanOrEqual(3);
  });
  it('一覧にない書体名は初期値に戻す。新しい書体名はそのまま読める', () => {
    expect(sanitize({ ...DEFAULT, font: { kind: 'bundled', name: 'Oswald' } }).font).toEqual({ kind: 'bundled', name: 'Oswald' });
    expect(sanitize({ ...DEFAULT, font: { kind: 'bundled', name: 'Doto' } }).font).toEqual(DEFAULT.font);
  });
});
