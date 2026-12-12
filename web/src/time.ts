// 時刻の窓口。同期を回し、正しい時刻と状態を返す。画面はここだけを見る。
import { type Estimate, type Monotonic, type Status, httpFetcher, statusOf, syncOnce } from './sync/timeSync';

/** iPhone アプリの小窓に渡す、この瞬間の時刻と同期の情報 */
export type FloatSnapshot = {
  /** 正しい時刻（UNIX ms）。一度も合わせられていなければ端末の時計 */
  nowMs: number;
  synced: boolean;
  /** 同期を一度でも試したか（「問い合わせ中」と「未同期」を分ける） */
  attempted: boolean;
  /** 合わせた時点の誤差（ms） */
  errorMs: number;
  /** 合わせてからの経過（ms） */
  syncAgeMs: number;
};

const RESYNC_MS = 60_000;
/** 単調時計と端末の時計の差がこれ以上変わったら、スリープ明けなどとみなして合わせ直す */
const JUMP_MS = 1000;

export class TimeService {
  private est: Estimate | null = null;
  private attempted = false;
  private running: Promise<void> | null = null;
  private timer: ReturnType<typeof setTimeout> | undefined;
  private lastGap = 0;
  readonly mono: Monotonic = { origin: performance.timeOrigin, now: () => performance.now() };
  lastError: string | null = null;
  private listeners = new Set<() => void>();

  constructor(private readonly url = '/api/time') {}

  start(): void {
    void this.sync();
    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'visible') void this.sync();
    });
    window.addEventListener('online', () => void this.sync());
    this.lastGap = Date.now() - (this.mono.origin + this.mono.now());
    setInterval(() => {
      const gap = Date.now() - (this.mono.origin + this.mono.now());
      if (Math.abs(gap - this.lastGap) > JUMP_MS) void this.sync();
      this.lastGap = gap;
    }, 2000);
  }

  onChange(fn: () => void): () => void {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }
  private emit(): void {
    for (const fn of this.listeners) fn();
  }

  get syncing(): boolean {
    return this.running !== null;
  }

  sync(): Promise<void> {
    if (this.running) return this.running;
    clearTimeout(this.timer);
    this.emit();
    this.running = (async () => {
      try {
        this.est = await syncOnce({ fetcher: httpFetcher(this.url), mono: this.mono });
        this.lastError = null;
      } catch (e) {
        this.lastError = e instanceof Error ? e.message : String(e);
        console.warn('時刻の同期に失敗しました:', this.lastError);
      } finally {
        this.attempted = true;
        this.running = null;
        this.timer = setTimeout(() => void this.sync(), RESYNC_MS);
        this.emit();
      }
    })();
    return this.running;
  }

  /** 正しい時刻（UNIX ms）。一度も合わせられていなければ端末の時計 */
  now(): number {
    const m = this.mono.origin + this.mono.now();
    return this.est ? m + this.est.offsetMs : Date.now();
  }

  status(): Status {
    return statusOf(this.est, this.mono.now(), this.attempted);
  }

  floatSnapshot(): FloatSnapshot {
    const m = this.mono.now();
    return {
      nowMs: this.now(),
      synced: this.est !== null,
      attempted: this.attempted,
      errorMs: this.est?.errorMs ?? 0,
      syncAgeMs: this.est ? m - this.est.at : 0,
    };
  }

  /** 最後に合わせた時点の正しい時刻（UNIX ms） */
  lastSyncAt(): number | null {
    return this.est ? this.mono.origin + this.est.at + this.est.offsetMs : null;
  }

}
