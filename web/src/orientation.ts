// iPhone アプリの中で開いたときだけ使える「画面の向き」の窓口。
// 向きの固定はアプリ側（ios/App/OrientationLock.swift）が行う。iPhone の Safari には、ページから向きを固定する機能がない。
import { L } from './i18n';

export type ScreenOrientation = 'landscape' | 'portrait';

type ReplyHandler = { postMessage(message: unknown): Promise<unknown> };

export function parseOrientation(value: unknown): ScreenOrientation {
  if (value === 'landscape' || value === 'portrait') return value;
  throw new Error(`アプリから想定外の向きが返りました: ${String(value)}`);
}

export const orientationLabel = (now: ScreenOrientation) => (now === 'landscape' ? L('縦にする', 'Portrait') : L('横にする', 'Landscape'));

export class NativeOrientation {
  private constructor(private readonly handler: ReplyHandler) {}

  /** アプリの中で開いているときだけ返す。ブラウザでは null */
  static find(win: Window): NativeOrientation | null {
    const handler = (win as Window & { webkit?: { messageHandlers?: { onsecOrientation?: ReplyHandler } } }).webkit
      ?.messageHandlers?.onsecOrientation;
    return handler ? new NativeOrientation(handler) : null;
  }

  async get(): Promise<ScreenOrientation> {
    return parseOrientation(await this.handler.postMessage({ action: 'get' }));
  }

  async set(value: ScreenOrientation): Promise<ScreenOrientation> {
    return parseOrientation(await this.handler.postMessage({ action: 'set', value }));
  }
}
