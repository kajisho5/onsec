// 電池の残量。iPhone ではアプリの中だけで読める（Safari には残量を読む機能がない）。
// パソコンの Chrome・Edge では navigator.getBattery() で読む。どちらもなければ出さない。

export type BatteryReading = { level: number; charging: boolean };

/** この割合以下で、充電していなければ、タップしなくても知らせる */
export const LOW_LEVEL = 0.2;

export const isLow = (r: BatteryReading) => !r.charging && r.level <= LOW_LEVEL;
export const percent = (r: BatteryReading) => Math.round(r.level * 100);

/**
 * アプリから返る値を読む。{ level: 0〜1, state: "charging" | "full" | "unplugged" }。
 * 残量が分からない（シミュレーターなど）ときは null が返る。
 */
export function parseNativeBattery(value: unknown): BatteryReading | null {
  if (value === null) return null;
  if (typeof value !== 'object') throw new Error(`アプリから想定外の電池の値が返りました: ${String(value)}`);
  const { level, state } = value as { level?: unknown; state?: unknown };
  if (typeof level !== 'number' || !(level >= 0 && level <= 1)) throw new Error(`電池の残量が正しくありません: ${String(level)}`);
  if (state !== 'charging' && state !== 'full' && state !== 'unplugged') throw new Error(`電池の状態が正しくありません: ${String(state)}`);
  return { level, charging: state !== 'unplugged' };
}

type ReplyHandler = { postMessage(message: unknown): Promise<unknown> };
type BatteryManagerLike = EventTarget & { level: number; charging: boolean };

const POLL_MS = 30_000;

/** 電池の残量を見張る。変わるたびに cb を呼ぶ（読めなくなったら null）。止める関数を返す */
export function watchBattery(win: Window, cb: (r: BatteryReading | null) => void): (() => void) | null {
  const native = (win as Window & { webkit?: { messageHandlers?: { onsecBattery?: ReplyHandler } } }).webkit?.messageHandlers
    ?.onsecBattery;
  if (native) {
    let stopped = false;
    const read = () => {
      native.postMessage({ action: 'get' }).then(
        (v) => !stopped && cb(parseNativeBattery(v)),
        (e: unknown) => {
          console.warn('電池の残量を読めませんでした', e);
          if (!stopped) cb(null);
        },
      );
    };
    const onVisible = () => win.document.visibilityState === 'visible' && read();
    read();
    const t = win.setInterval(read, POLL_MS);
    win.document.addEventListener('visibilitychange', onVisible);
    return () => {
      stopped = true;
      win.clearInterval(t);
      win.document.removeEventListener('visibilitychange', onVisible);
    };
  }
  const nav = win.navigator as Navigator & { getBattery?: () => Promise<BatteryManagerLike> };
  if (typeof nav.getBattery !== 'function') return null;
  let manager: BatteryManagerLike | null = null;
  let stopped = false;
  const emit = () => {
    if (!manager || stopped) return;
    // 電池のないパソコンは「充電中・100%」と答えるので出さない
    cb(manager.charging && manager.level === 1 ? null : { level: manager.level, charging: manager.charging });
  };
  nav.getBattery().then(
    (m) => {
      manager = m;
      m.addEventListener('levelchange', emit);
      m.addEventListener('chargingchange', emit);
      emit();
    },
    (e: unknown) => console.warn('電池の残量を読めませんでした', e),
  );
  return () => {
    stopped = true;
    manager?.removeEventListener('levelchange', emit);
    manager?.removeEventListener('chargingchange', emit);
  };
}
