import { describe, expect, it } from 'vitest';
import { NativeOrientation, orientationLabel, parseOrientation } from './orientation';

const fakeWindow = (reply: (m: unknown) => unknown) => {
  const sent: unknown[] = [];
  const win = {
    webkit: { messageHandlers: { onsecOrientation: { postMessage: async (m: unknown) => (sent.push(m), reply(m)) } } },
  } as unknown as Window;
  return { win, sent };
};

describe('画面の向き', () => {
  it('ブラウザ（アプリの窓口がない）では使えない', () => {
    expect(NativeOrientation.find({} as Window)).toBeNull();
  });

  it('今の向きを聞き、向きを変える', async () => {
    let now = 'landscape';
    const { win, sent } = fakeWindow((m) => {
      const msg = m as { action: string; value?: string };
      if (msg.action === 'set') now = msg.value!;
      return now;
    });
    const o = NativeOrientation.find(win)!;
    expect(await o.get()).toBe('landscape');
    expect(await o.set('portrait')).toBe('portrait');
    expect(sent).toEqual([{ action: 'get' }, { action: 'set', value: 'portrait' }]);
  });

  it('想定外の返事はエラーにする', async () => {
    expect(() => parseOrientation('upside-down')).toThrow();
    const o = NativeOrientation.find(fakeWindow(() => undefined).win)!;
    await expect(o.get()).rejects.toThrow();
  });

  it('ボタンの文字は「今と反対の向き」', () => {
    expect(orientationLabel('landscape')).toBe('縦にする');
    expect(orientationLabel('portrait')).toBe('横にする');
  });
});
