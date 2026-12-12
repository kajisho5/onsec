// エフェクトを別スレッドで描く。重くなっても数字の更新（メインのスレッド）を止めない。
/// <reference lib="webworker" />
import type { FromWorker, ToWorker } from './protocol';
import { EffectRenderer, FrameLoop } from './renderer';

const scope = self as unknown as DedicatedWorkerGlobalScope;
const post = (m: FromWorker) => scope.postMessage(m);

let canvas: OffscreenCanvas | null = null;
let loop: FrameLoop | null = null;
let offsetMs = 0;
let cssW = 0;
let cssH = 0;

// requestAnimationFrame が Worker で使えない環境では、約60コマ／秒のタイマーで代える
const raf: (cb: (t: number) => void) => number =
  typeof scope.requestAnimationFrame === 'function'
    ? (cb) => scope.requestAnimationFrame(cb)
    : (cb) => setTimeout(() => cb(performance.now()), 1000 / 60) as unknown as number;
const caf: (h: number) => void =
  typeof scope.cancelAnimationFrame === 'function' ? (h) => scope.cancelAnimationFrame(h) : (h) => clearTimeout(h);

const applySize = () => {
  if (!canvas || !loop) return;
  canvas.width = Math.max(1, Math.round(cssW * loop.scale));
  canvas.height = Math.max(1, Math.round(cssH * loop.scale));
};

scope.onmessage = (e: MessageEvent<ToWorker>) => {
  const m = e.data;
  try {
    switch (m.type) {
      case 'init': {
        canvas = m.canvas;
        const r = new EffectRenderer(canvas);
        loop = new FrameLoop(
          r,
          raf,
          caf,
          () => performance.now(),
          () => performance.timeOrigin + performance.now() + offsetMs,
          (reduction) => post({ type: 'reduced', reduction }),
          applySize,
          (message) => post({ type: 'error', message }),
        );
        loop.scale = m.scale;
        post({ type: 'ready', ok: r.ok });
        break;
      }
      case 'size':
        cssW = m.width;
        cssH = m.height;
        applySize();
        break;
      case 'params':
        loop?.setParams(m.params);
        break;
      case 'clock':
        offsetMs = m.offsetMs;
        break;
      case 'run':
        loop?.setRunning(m.on);
        break;
    }
  } catch (err) {
    post({ type: 'error', message: err instanceof Error ? err.message : String(err) });
  }
};
