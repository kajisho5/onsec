import { describe, expect, it } from 'vitest';
import { dateLabel, errorLabel, hms, hourParts, sinceLabel, timeLabel, toJst } from './format';

describe('toJst', () => {
  it('UTC から 9 時間進めた日本時間になる（日付またぎも）', () => {
    const p = toJst(Date.UTC(2026, 11, 12, 15, 30, 5, 999));
    expect(hms(p)).toBe('00:30:05');
    expect(dateLabel(p)).toBe('2026年12月13日（日）');
  });
  it('ミリ秒は切り捨てて秒が早く変わらない', () => {
    expect(hms(toJst(Date.UTC(2026, 0, 1, 0, 0, 0, 999.9)))).toBe('09:00:00');
  });
});

describe('labels', () => {
  it('誤差', () => {
    expect(errorLabel(0.2)).toBe('±1ミリ秒');
    expect(errorLabel(12.4)).toBe('±12ミリ秒');
    expect(errorLabel(1430)).toBe('±1.4秒');
  });
  it('経過', () => {
    expect(sinceLabel(12 * 60_000 + 5000)).toBe('12分');
    expect(sinceLabel(125 * 60_000)).toBe('2時間5分');
    expect(sinceLabel(120 * 60_000)).toBe('2時間');
  });
});

describe('hourParts（12時間表示）', () => {
  it('24時間はそのまま2桁', () => {
    expect(hourParts(7, 'h24')).toEqual({ hour: '07', period: '' });
    expect(hourParts(19, 'h24')).toEqual({ hour: '19', period: '' });
  });
  it('AM/PM：午前0時は 12 AM、正午は 12 PM、先頭の0はつけない', () => {
    expect(hourParts(0, 'h12en')).toEqual({ hour: '12', period: 'AM' });
    expect(hourParts(7, 'h12en')).toEqual({ hour: '7', period: 'AM' });
    expect(hourParts(12, 'h12en')).toEqual({ hour: '12', period: 'PM' });
    expect(hourParts(19, 'h12en')).toEqual({ hour: '7', period: 'PM' });
    expect(hourParts(23, 'h12en')).toEqual({ hour: '11', period: 'PM' });
  });
  it('午前/午後：午前0時は 午前0、正午は 午後0', () => {
    expect(hourParts(0, 'h12ja')).toEqual({ hour: '0', period: '午前' });
    expect(hourParts(11, 'h12ja')).toEqual({ hour: '11', period: '午前' });
    expect(hourParts(12, 'h12ja')).toEqual({ hour: '0', period: '午後' });
    expect(hourParts(19, 'h12ja')).toEqual({ hour: '7', period: '午後' });
  });
  it('小さな文字用の表し方', () => {
    const p = { y: 2026, mo: 12, d: 12, wd: '土', h: 19, mi: 46, s: 5 };
    expect(timeLabel(p, 'h24')).toBe('19:46:05');
    expect(timeLabel(p, 'h12en')).toBe('7:46:05 PM');
    expect(timeLabel(p, 'h12ja')).toBe('午後7:46:05');
  });
});
