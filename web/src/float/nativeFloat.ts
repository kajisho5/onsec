// iPhone アプリの中だけで使える「フロート表示」の窓口。
// 小窓はアプリ側（ios/App/ClockPip.swift）が iPhone 本体のピクチャ・イン・ピクチャで出す。
// Web の動画の小窓は、アプリを裏に回すと画面の処理が止まり、時計も止まるおそれがあるため使わない。
import type { Appearance } from '../appearance/appearance';
import type { FloatSnapshot } from '../time';

type ReplyHandler = { postMessage(message: unknown): Promise<unknown> };

/** アプリに渡す内容。時刻はこの瞬間の正しい時刻で、アプリ側は受け取ってからの経過時間を足して進める */
export type NativeFloatParams = FloatSnapshot & {
  digit: string;
  separator: string;
  sub: string;
  warn: string;
  stop: string;
  bg: string;
  weight: number;
};

export const nativeFloatParams = (snap: FloatSnapshot, a: Appearance): NativeFloatParams => ({
  ...snap,
  digit: a.digit,
  separator: a.separator,
  sub: a.sub,
  warn: a.warn,
  stop: a.stop,
  bg: a.bgColor,
  weight: a.weight,
});

export function parseFloatState(value: unknown): 'open' | 'closed' {
  if (value === 'open' || value === 'closed') return value;
  throw new Error(`アプリから想定外の答えが返りました: ${String(value)}`);
}

export class NativeFloat {
  private constructor(private readonly handler: ReplyHandler) {}

  /** アプリの中で、この端末が小窓に対応しているときだけ返す。ブラウザでは null */
  static find(win: Window): NativeFloat | null {
    const handler = (win as Window & { webkit?: { messageHandlers?: { onsecFloat?: ReplyHandler } } }).webkit?.messageHandlers
      ?.onsecFloat;
    return handler ? new NativeFloat(handler) : null;
  }

  /** 開いていれば閉じ、閉じていれば開く。開いた後の状態を返す */
  async toggle(p: NativeFloatParams): Promise<'open' | 'closed'> {
    return parseFloatState(await this.handler.postMessage({ action: 'toggle', params: p }));
  }

  /** 時刻や見た目が変わったら知らせる（小窓が閉じていても、次に開くときのために覚えておく） */
  async update(p: NativeFloatParams): Promise<void> {
    await this.handler.postMessage({ action: 'update', params: p });
  }
}
