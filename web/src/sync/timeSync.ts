// 時刻合わせ（HTTP で NTP と同じ考え方をする）
// 端末の単調時計（performance.now）に補正値を足して正しい時刻を出す。
// 端末の時計（Date.now）は使わないので、端末の時計を誰かが変えても表示はぶれない。

export type Sample = {
  /** 問い合わせを送った時刻（単調時計, ms） */
  sentAt: number;
  /** 応答を受け取った時刻（単調時計, ms） */
  receivedAt: number;
  /** サーバーがリクエストを受け取った時刻（UNIX ms） */
  serverTime: number;
};

export type Estimate = {
  /** 正しい時刻 = 単調時計の UNIX 換算 + offsetMs */
  offsetMs: number;
  /** 誤差の上限（往復時間の半分） */
  errorMs: number;
  /** 合わせた時点（単調時計, ms） */
  at: number;
};

/** 単調時計の値を UNIX ms に直すための基準 */
export type Monotonic = { origin: number; now: () => number };

/**
 * 往復時間が一番短い1回だけを使う。
 * サーバーの時刻はリクエスト到着時点の値なので、往復の真ん中の時点の時刻とみなす。
 */
export function estimate(samples: readonly Sample[], origin: number): Estimate | null {
  let best: Sample | null = null;
  for (const s of samples) {
    const rtt = s.receivedAt - s.sentAt;
    if (!(rtt >= 0) || !Number.isFinite(s.serverTime)) continue;
    if (best === null || rtt < best.receivedAt - best.sentAt) best = s;
  }
  if (best === null) return null;
  const rtt = best.receivedAt - best.sentAt;
  const mid = best.sentAt + rtt / 2;
  return { offsetMs: best.serverTime - (origin + mid), errorMs: rtt / 2, at: best.receivedAt };
}

/** 端末の時計の進み方のずれとして見込む量（50ppm = 1秒あたり 0.05ms） */
export const DRIFT_PER_MS = 50e-6;
/** これより長く同期していないと「注意」 */
export const STALE_AFTER_MS = 5 * 60_000;
/** 誤差がこれを超えると「注意」 */
export const MAX_GOOD_ERROR_MS = 50;

export type Status =
  | { kind: 'first' } // 初回の問い合わせ中
  | { kind: 'unsynced' } // 一度も合わせられていない
  | { kind: 'synced'; errorMs: number }
  | { kind: 'stale'; reason: 'old'; sinceMs: number; errorMs: number }
  | { kind: 'stale'; reason: 'slow'; errorMs: number };

/** 合わせてからの経過を含めた、今の誤差の上限 */
export function currentError(e: Estimate, monoNow: number): number {
  return e.errorMs + Math.max(0, monoNow - e.at) * DRIFT_PER_MS;
}

export function statusOf(e: Estimate | null, monoNow: number, attempted: boolean): Status {
  if (e === null) return attempted ? { kind: 'unsynced' } : { kind: 'first' };
  const since = monoNow - e.at;
  const err = currentError(e, monoNow);
  if (since > STALE_AFTER_MS) return { kind: 'stale', reason: 'old', sinceMs: since, errorMs: err };
  if (err > MAX_GOOD_ERROR_MS) return { kind: 'stale', reason: 'slow', errorMs: err };
  return { kind: 'synced', errorMs: err };
}

export type Fetcher = (signal: AbortSignal) => Promise<number>;

/** サーバーの /api/time に問い合わせ、受け取った時刻（UNIX ms）を返す */
export const httpFetcher =
  (url: string): Fetcher =>
  async (signal) => {
    const res = await fetch(`${url}?r=${Math.random().toString(36).slice(2)}`, {
      cache: 'no-store',
      signal,
    });
    if (!res.ok) throw new Error(`時刻サーバーの応答が異常です（${res.status}）`);
    const body: unknown = await res.json();
    const t = (body as { t?: unknown }).t;
    if (typeof t !== 'number' || !Number.isFinite(t)) throw new Error('時刻サーバーの応答の形が違います');
    return t;
  };

export type SyncOptions = {
  fetcher: Fetcher;
  mono: Monotonic;
  /** 1回の同期で問い合わせる回数 */
  rounds?: number;
  /** 1回の問い合わせの待ち時間の上限 */
  timeoutMs?: number;
};

/** 何回か問い合わせて推定する。全部失敗したら最後のエラーを投げる */
export async function syncOnce(opt: SyncOptions): Promise<Estimate> {
  const rounds = opt.rounds ?? 8;
  const timeoutMs = opt.timeoutMs ?? 3000;
  const samples: Sample[] = [];
  let lastError: unknown = null;
  for (let i = 0; i < rounds; i++) {
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), timeoutMs);
    const sentAt = opt.mono.now();
    try {
      const serverTime = await opt.fetcher(ctrl.signal);
      samples.push({ sentAt, receivedAt: opt.mono.now(), serverTime });
    } catch (e) {
      lastError = e;
    } finally {
      clearTimeout(timer);
    }
  }
  const e = estimate(samples, opt.mono.origin);
  if (e === null) throw lastError ?? new Error('時刻サーバーに届きませんでした');
  return e;
}
