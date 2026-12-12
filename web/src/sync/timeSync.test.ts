import { describe, expect, it } from 'vitest';
import { DRIFT_PER_MS, type Monotonic, STALE_AFTER_MS, estimate, statusOf, syncOnce } from './timeSync';

describe('estimate', () => {
  it('往復が一番短い回を使い、往復の真ん中をサーバー時刻とみなす', () => {
    const origin = 1_000_000;
    // 本当の時刻 = origin + mono + 500（端末が 500ms 遅れている）
    const e = estimate(
      [
        { sentAt: 0, receivedAt: 200, serverTime: origin + 0 + 500 + 150 }, // 行きが遅い回（rtt 200）
        { sentAt: 300, receivedAt: 320, serverTime: origin + 310 + 500 }, // 最良（rtt 20）
        { sentAt: 400, receivedAt: 480, serverTime: origin + 420 + 500 },
      ],
      origin,
    );
    expect(e).not.toBeNull();
    expect(e!.offsetMs).toBe(500);
    expect(e!.errorMs).toBe(10);
    expect(e!.at).toBe(320);
  });

  it('使える回がなければ null', () => {
    expect(estimate([], 0)).toBeNull();
    expect(estimate([{ sentAt: 10, receivedAt: 5, serverTime: 1 }], 0)).toBeNull();
    expect(estimate([{ sentAt: 0, receivedAt: 5, serverTime: Number.NaN }], 0)).toBeNull();
  });
});

describe('statusOf', () => {
  const e = { offsetMs: 0, errorMs: 12, at: 1000 };
  it('初回の問い合わせ前と、一度も合わなかったとき', () => {
    expect(statusOf(null, 0, false)).toEqual({ kind: 'first' });
    expect(statusOf(null, 0, true)).toEqual({ kind: 'unsynced' });
  });
  it('合わせた直後は同期済み。経過に応じて誤差が増える', () => {
    const s = statusOf(e, 1000 + 60_000, true);
    expect(s.kind).toBe('synced');
    if (s.kind === 'synced') expect(s.errorMs).toBeCloseTo(12 + 60_000 * DRIFT_PER_MS);
  });
  it('5分を超えると注意（止まっている）', () => {
    const s = statusOf(e, 1000 + STALE_AFTER_MS + 1, true);
    expect(s).toMatchObject({ kind: 'stale', reason: 'old' });
  });
  it('誤差が 50ms を超えると注意（回線が遅い）', () => {
    expect(statusOf({ ...e, errorMs: 90 }, 1000, true)).toMatchObject({ kind: 'stale', reason: 'slow' });
  });
});

describe('syncOnce', () => {
  it('失敗した回は飛ばして推定する', async () => {
    let t = 0;
    const mono: Monotonic = { origin: 0, now: () => t };
    let i = 0;
    const res = await syncOnce({
      mono,
      rounds: 3,
      fetcher: async () => {
        i++;
        if (i === 2) throw new Error('down');
        t += 40; // 往復 40ms
        return t - 20 + 1000; // 真ん中の時点で 1000ms 進んでいる
      },
    });
    expect(res.offsetMs).toBe(1000);
    expect(res.errorMs).toBe(20);
  });
  it('全部失敗したらエラーを投げる', async () => {
    await expect(
      syncOnce({ mono: { origin: 0, now: () => 0 }, rounds: 2, fetcher: async () => Promise.reject(new Error('down')) }),
    ).rejects.toThrow('down');
  });
});
