import { describe, expect, it } from 'vitest';
import { TEMPLATES } from '../appearance/appearance';
import { glyphsKey } from './glyphs';
import { NativeFloat, nativeFloatParams, parseFloatState } from './nativeFloat';

const fakeGlyphs = async (_d: Document, a: Parameters<typeof glyphsKey>[0]) => ({
  key: glyphsKey(a), height: 10, baseline: 8, normal: {}, stopped: {}, period: {}, periodHeight: 0, periodBaseline: 0,
});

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
    const nf = NativeFloat.find(win as unknown as Window, fakeGlyphs)!;
    await expect(nf.toggle(() => snap, TEMPLATES[0]!.value)).resolves.toBe('closed');
    expect(sent[0]).toMatchObject({ action: 'toggle', params: { nowMs: snap.nowMs, display: 'digital', analogKey: '' } });
    expect((sent[0] as { params: object }).params).not.toHaveProperty('analog');
    // デジタルのときは字の画像を渡す。同じ見た目なら、更新では送り直さない
    expect((sent[0] as { params: { glyphs?: { key: string } } }).params.glyphs?.key).toBe(glyphsKey(TEMPLATES[0]!.value));
    await nf.update(() => snap, TEMPLATES[0]!.value);
    expect((sent[1] as { params: object }).params).not.toHaveProperty('glyphs');
    await nf.update(() => snap, { ...TEMPLATES[0]!.value, weight: 300 });
    expect((sent[2] as { params: object }).params).toHaveProperty('glyphs');
  });

  it('アナログのときは、どの部品で描くかの印と、時刻の表し方を渡す', () => {
    const a = { ...TEMPLATES[0]!.value, display: 'analog' as const, analogFace: 'station' as const, hourFormat: 'h12ja' as const };
    const p = nativeFloatParams(snap, a);
    expect(p.display).toBe('analog');
    expect(p.hourFormat).toBe('h12ja');
    expect(p.analogKey).toContain('station');
    expect(nativeFloatParams(snap, { ...a, digit: '#FF0000' }).analogKey).not.toBe(p.analogKey);
  });
});
