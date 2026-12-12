// メインと Worker のやり取り
import type { Reduction, RenderParams } from './renderer';

export type ToWorker =
  | { type: 'init'; canvas: OffscreenCanvas; scale: number }
  | { type: 'size'; width: number; height: number } // CSS ピクセル
  | { type: 'params'; params: RenderParams }
  | { type: 'clock'; offsetMs: number } // 正しい時刻 = timeOrigin + performance.now() + offsetMs
  | { type: 'run'; on: boolean };

export type FromWorker = { type: 'ready'; ok: boolean } | { type: 'reduced'; reduction: Reduction } | { type: 'error'; message: string };
