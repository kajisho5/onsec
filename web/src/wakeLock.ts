// 画面を消さない（Screen Wake Lock API）。表に戻るたびに取り直す。
type Sentinel = { released: boolean; release(): Promise<void> };
type WakeLockNav = Navigator & { wakeLock?: { request(type: 'screen'): Promise<Sentinel> } };

export function keepScreenOn(): void {
  const nav = navigator as WakeLockNav;
  if (!nav.wakeLock) {
    console.warn('このブラウザは画面の自動消灯を止められません（端末の設定で自動ロックを長くしてください）');
    return;
  }
  let lock: Sentinel | null = null;
  const acquire = async () => {
    if (document.visibilityState !== 'visible' || (lock && !lock.released)) return;
    try {
      lock = await nav.wakeLock!.request('screen');
    } catch (e) {
      console.warn('画面の自動消灯を止められませんでした:', e);
    }
  };
  void acquire();
  document.addEventListener('visibilitychange', () => void acquire());
  // ブラウザによっては操作のあとでないと取れないので、最初の操作でも取り直す
  window.addEventListener('pointerdown', () => void acquire(), { once: true });
}
