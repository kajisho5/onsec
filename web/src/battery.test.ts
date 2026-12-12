import { describe, expect, it } from 'vitest';
import { isLow, parseNativeBattery, percent } from './battery';

describe('parseNativeBattery', () => {
  it('アプリの値を読む', () => {
    expect(parseNativeBattery({ level: 0.82, state: 'unplugged' })).toEqual({ level: 0.82, charging: false });
    expect(parseNativeBattery({ level: 1, state: 'full' })).toEqual({ level: 1, charging: true });
    expect(parseNativeBattery({ level: 0.1, state: 'charging' })).toEqual({ level: 0.1, charging: true });
  });
  it('分からないときは null', () => {
    expect(parseNativeBattery(null)).toBeNull();
  });
  it('おかしな値は失敗にする', () => {
    expect(() => parseNativeBattery({ level: -1, state: 'unplugged' })).toThrow();
    expect(() => parseNativeBattery({ level: 0.5, state: 'unknown' })).toThrow();
    expect(() => parseNativeBattery('0.5')).toThrow();
  });
});

describe('isLow', () => {
  it('20% 以下で充電していないときだけ知らせる', () => {
    expect(isLow({ level: 0.2, charging: false })).toBe(true);
    expect(isLow({ level: 0.21, charging: false })).toBe(false);
    expect(isLow({ level: 0.05, charging: true })).toBe(false);
  });
  it('割合は四捨五入', () => {
    expect(percent({ level: 0.825, charging: false })).toBe(83);
  });
});
