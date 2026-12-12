import { describe, expect, it } from 'vitest';
import { dateLabel, errorLabel, hms, sinceLabel, toJst } from './format';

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
