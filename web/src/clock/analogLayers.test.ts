import { describe, expect, it } from 'vitest';
import { ANALOG_FACE_IDS } from '../appearance/appearance';
import { analogFace } from './analogFaces';
import { SECOND_DOT, layerSources, layerSvg } from './analogLayers';

const colors = { digit: '#E8E6E1', separator: '#8A8D90', sub: '#55585C', bg: '#0B0C0D' };

describe('analogLayers', () => {
  it('色の変数を、決まった色に置き換えた単独の SVG にする', () => {
    const svg = layerSvg('<line stroke="var(--digit)"/><line stroke="var(--sep)"/><text fill="var(--sub)">1</text>', colors);
    expect(svg).toContain('stroke="#E8E6E1"');
    expect(svg).toContain('stroke="#8A8D90"');
    expect(svg).toContain('fill="#55585C"');
    expect(svg).toContain('viewBox="-150 -150 300 300"');
    expect(svg).not.toContain('var(--');
  });

  it('決めていない色が残っていたら止める（黒く塗られた絵を出さない）', () => {
    expect(() => layerSvg('<line stroke="var(--warn)"/>', colors)).toThrow();
  });

  it('12種すべての文字盤を、色を決めた部品に分けられる', () => {
    for (const id of ANALOG_FACE_IDS) {
      const src = layerSources(analogFace(id), colors);
      for (const part of Object.values(src)) expect(part).not.toContain('var(--');
      expect(src.dial.length).toBeGreaterThan(100);
    }
  });

  it('「秒の点」の秒は、外周を回る点', () => {
    expect(layerSources(analogFace('dotsec'), colors).second).toContain(SECOND_DOT.replace('var(--digit)', colors.digit));
  });
});
