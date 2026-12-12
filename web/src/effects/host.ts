// メイン側の窓口：canvas を置き、Worker（OffscreenCanvas）か、使えなければメインのスレッドで描く。
import { L } from '../i18n';
import { type Appearance, effectColor, hexToRgb } from '../appearance/appearance';
import type { TimeService } from '../time';
import type { FromWorker, ToWorker } from './protocol';
import { EffectRenderer, FrameLoop, type Reduction, type RenderParams } from './renderer';

let webgl2Cache: boolean | null = null;
/** この端末で WebGL2 が使えるか */
export function webgl2Supported(): boolean {
  if (webgl2Cache === null) {
    try {
      const c = document.createElement('canvas');
      const gl = c.getContext('webgl2');
      webgl2Cache = gl !== null;
      gl?.getExtension('WEBGL_lose_context')?.loseContext();
    } catch {
      webgl2Cache = false;
    }
  }
  return webgl2Cache;
}

const offscreenSupported = (canvas: HTMLCanvasElement): boolean =>
  typeof canvas.transferControlToOffscreen === 'function' && typeof Worker !== 'undefined';

export function toParams(a: Appearance): RenderParams {
  const [r, g, b] = hexToRgb(effectColor(a));
  return {
    id: a.effect.id,
    strength: a.effect.strength,
    speed: a.effect.speed,
    color: [r / 255, g / 255, b / 255],
    particles: a.effect.particles,
    syncToSecond: a.effect.syncToSecond,
    lowPower: a.effect.lowPower,
  };
}

export class EffectHost {
  readonly canvas: HTMLCanvasElement;
  private worker: Worker | null = null;
  private local: { loop: FrameLoop } | null = null;
  private ro: ResizeObserver;
  private params: RenderParams | null = null;
  private enabled = false;
  private clockTimer: ReturnType<typeof setInterval>;
  private readonly scale: number;
  private cssW = 0;
  private cssH = 0;

  constructor(
    private readonly win: Window,
    parent: HTMLElement,
    private readonly time: TimeService,
    private readonly onNotice: (text: string) => void,
  ) {
    const doc = win.document;
    this.canvas = doc.createElement('canvas');
    this.canvas.className = 'fx';
    this.canvas.setAttribute('aria-hidden', 'true');
    parent.prepend(this.canvas);
    this.scale = Math.min(2, win.devicePixelRatio || 1);

    if (offscreenSupported(this.canvas)) {
      const off = this.canvas.transferControlToOffscreen();
      this.worker = new Worker(new URL('./worker.ts', import.meta.url), { type: 'module' });
      this.worker.onmessage = (e: MessageEvent<FromWorker>) => this.fromWorker(e.data);
      this.worker.onerror = (e) => {
        console.warn('エフェクトの Worker でエラー:', e.message);
        this.onNotice(L('背景エフェクトを止めました（この端末で描けませんでした）', 'Background effect stopped (this device could not draw it)'));
      };
      this.send({ type: 'init', canvas: off, scale: this.scale }, [off]);
    } else {
      const r = new EffectRenderer(this.canvas);
      const loop = new FrameLoop(
        r,
        (cb) => win.requestAnimationFrame(cb),
        (h) => win.cancelAnimationFrame(h),
        () => win.performance.now(),
        () => this.time.now(),
        (red) => this.reduced(red),
        () => this.applyLocalSize(),
        (msg) => this.failed(msg),
      );
      loop.scale = this.scale;
      this.local = { loop };
    }

    this.ro = new (win as Window & typeof globalThis).ResizeObserver((entries) => {
      const box = entries[0]?.contentRect;
      if (!box) return;
      this.cssW = box.width;
      this.cssH = box.height;
      if (this.worker) this.send({ type: 'size', width: box.width, height: box.height });
      else this.applyLocalSize();
    });
    this.ro.observe(this.canvas);
    doc.addEventListener('visibilitychange', this.updateRunning);
    // 正しい時刻と、この画面の単調時計との差を Worker に伝える（同期のたびと、念のため毎秒）
    this.sendClock();
    this.clockTimer = setInterval(this.sendClock, 1000);
  }

  private send(m: ToWorker, transfer: Transferable[] = []): void {
    this.worker?.postMessage(m, transfer);
  }

  private sendClock = (): void => {
    if (!this.worker) return;
    const offsetMs = this.time.now() - (performance.timeOrigin + performance.now());
    this.send({ type: 'clock', offsetMs });
  };

  private applyLocalSize(): void {
    if (!this.local) return;
    this.canvas.width = Math.max(1, Math.round(this.cssW * this.local.loop.scale));
    this.canvas.height = Math.max(1, Math.round(this.cssH * this.local.loop.scale));
  }

  private fromWorker(m: FromWorker): void {
    if (m.type === 'ready' && !m.ok) this.failed('WebGL2 を使えません');
    else if (m.type === 'reduced') this.reduced(m.reduction);
    else if (m.type === 'error') this.failed(m.message);
  }

  private reduced(r: Reduction): void {
    const n = (x: number) => L(x >= 10000 ? `${x / 10000}万` : `${x / 1000}千`, `${x / 1000}k`);
    if (r.what === 'particles') this.onNotice(L(`動きが重いため、粒子を ${n(r.from)} → ${n(r.to)} に減らしました`, `Running slowly, so particles were reduced from ${n(r.from)} to ${n(r.to)}`));
    else this.onNotice(L('動きが重いため、背景の細かさを下げました', 'Running slowly, so effect detail was lowered'));
  }

  private failed(message: string): void {
    console.warn('背景エフェクトを止めました:', message);
    this.onNotice(L('背景エフェクトを止めました（この端末で描けませんでした）', 'Background effect stopped (this device could not draw it)'));
    this.enabled = false;
    this.canvas.hidden = true;
    if (this.params) this.params = { ...this.params, id: 'none' };
    if (this.params && this.worker) this.send({ type: 'params', params: this.params });
    else if (this.params) this.local?.loop.setParams(this.params);
    this.updateRunning();
  }

  /** 設定を反映する。enabled=false なら描かない（フロート表示でオフのときなど） */
  set(a: Appearance, enabled: boolean): void {
    this.enabled = enabled && a.effect.id !== 'none';
    this.params = toParams(enabled ? a : { ...a, effect: { ...a.effect, id: 'none' } });
    this.canvas.hidden = !this.enabled;
    if (this.worker) this.send({ type: 'params', params: this.params });
    else this.local?.loop.setParams(this.params);
    this.updateRunning();
  }

  private updateRunning = (): void => {
    const on = this.params !== null && this.win.document.visibilityState === 'visible';
    // 「なし」のときも1回は回して画面を消す（FrameLoop が自分で止まる）
    if (this.worker) {
      this.send({ type: 'run', on: false });
      this.send({ type: 'run', on });
    } else if (this.local) {
      this.local.loop.setRunning(false);
      this.local.loop.setRunning(on);
    }
  };

  destroy(): void {
    clearInterval(this.clockTimer);
    this.ro.disconnect();
    this.win.document.removeEventListener('visibilitychange', this.updateRunning);
    this.worker?.terminate();
    this.local?.loop.setRunning(false);
    this.canvas.remove();
  }
}
