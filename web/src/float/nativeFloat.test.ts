import { describe, expect, it } from 'vitest';
import { TEMPLATES } from '../appearance/appearance';
import { NativeFloat, nativeFloatParams, parseFloatState } from './nativeFloat';

const snap = { nowMs: 1_800_000_000_000, synced: true, attempted: true, errorMs: 12, syncAgeMs: 3000 };

describe('nativeFloat', () => {
  it('ブラウザ（アプリの窓口がない）では使わない', () => {
    expect(NativeFloat.find({} as Window)).toBeNull();
  });

  it('見た目の色と太さを、時刻の情報と一緒に渡す', () => {
    const a = TEMPLATES[0]!.value;
    const p = nativeFloatParams(snap, a);
    expect(p).toMatchObject({ ...snap, digit: a.digit, separator: a.separator, bg: a.bgColor, weight: a.weight });
  });

  it('開閉の答えは open / closed だけを受け付ける', async () => {
    expect(parseFloatState('open')).toBe('open');
    expect(() => parseFloatState('opened')).toThrow();
    const sent: unknown[] = [];
    const win = { webkit: { messageHandlers: { onsecFloat: { postMessage: async (m: unknown) => (sent.push(m), 'closed') } } } };
    const nf = NativeFloat.find(win as unknown as Window)!;
    await expect(nf.toggle(nativeFloatParams(snap, TEMPLATES[0]!.value))).resolves.toBe('closed');
    expect(sent[0]).toMatchObject({ action: 'toggle', params: { nowMs: snap.nowMs } });
  });
});
