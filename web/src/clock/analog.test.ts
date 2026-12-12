import { describe, expect, it } from 'vitest';
import { ANALOG_FACE_IDS, DEFAULT, sanitize } from '../appearance/appearance';
import { litPath, sectorPath } from './analog';
import { ANALOG_FACES, handAngles } from './analogFaces';

describe('アナログの針', () => {
  it('00秒で秒針は12時（0度）、15秒で3時、45秒で9時', () => {
    expect(handAngles({ h: 12, mi: 0, s: 0 }, 0, 'tick').second).toBe(0);
    expect(handAngles({ h: 12, mi: 0, s: 15 }, 999, 'tick').second).toBe(90);
    expect(handAngles({ h: 12, mi: 0, s: 45 }, 0, 'tick').second).toBe(270);
  });
  it('「1秒ごと」は秒の途中で動かない。「なめらか」は進む', () => {
    expect(handAngles({ h: 0, mi: 0, s: 10 }, 500, 'tick').second).toBe(60);
    expect(handAngles({ h: 0, mi: 0, s: 10 }, 500, 'sweep').second).toBe(63);
  });
  it('時針：19:30 は 12時間の文字盤で 7時半（225度）、24時間の文字盤で 292.5度', () => {
    expect(handAngles({ h: 19, mi: 30, s: 0 }, 0, 'tick').hour).toBe(225);
    expect(handAngles({ h: 19, mi: 30, s: 0 }, 0, 'tick', true).hour).toBe(292.5);
  });
  it('分針は秒の分だけ進む（45分30秒 → 273度）', () => {
    expect(handAngles({ h: 0, mi: 45, s: 30 }, 0, 'tick').minute).toBe(273);
  });
  it('扇形：0度は描かない、90度は右上の4分の1', () => {
    expect(sectorPath(0)).toBe('');
    expect(sectorPath(90)).toBe('M 0 0 L 0 -132 A 132 132 0 0 1 132.00 -0.00 Z');
  });
  it('文字盤は12種類で、設定の id と一致する', () => {
    expect(ANALOG_FACES.map((f) => f.id)).toEqual([...ANALOG_FACE_IDS]);
  });
});

describe('表示の設定の読み戻し', () => {
  it('古い設定（項目がない）はデジタル・24時間で読む', () => {
    const a = sanitize({ digit: '#FFFFFF' });
    expect(a.display).toBe('digital');
    expect(a.hourFormat).toBe('h24');
    expect(a.analogFace).toBe(DEFAULT.analogFace);
  });
  it('おかしな値は初期値に戻す', () => {
    const a = sanitize({ display: 'x', analogFace: 'nope', secondMotion: 1, hourFormat: 'h13' });
    expect([a.display, a.analogFace, a.secondMotion, a.hourFormat]).toEqual(['digital', DEFAULT.analogFace, 'tick', 'h24']);
  });
  it('正しい値はそのまま', () => {
    const a = sanitize({ display: 'analog', analogFace: 'roman', secondMotion: 'sweep', hourFormat: 'h12ja' });
    expect([a.display, a.analogFace, a.secondMotion, a.hourFormat]).toEqual(['analog', 'roman', 'sweep', 'h12ja']);
  });
});

describe('litPath（実物風の文字盤の光る範囲）', () => {
  it('0 秒は 12 時の点だけ（前後 3 度）', () => {
    expect(litPath(0)).toBe('M 0 0 L -11.25 -214.71 A 215 215 0 0 1 11.25 -214.71 Z');
  });
  it('30 秒は半分より 3 度ずつ広い（大きい弧）', () => {
    expect(litPath(30)).toMatch(/ A 215 215 0 1 1 /);
  });
  it('59 秒は全部（円）', () => {
    expect(litPath(59)).toBe('M 0 -215 A 215 215 0 1 1 0 215 A 215 215 0 1 1 0 -215 Z');
  });
});
