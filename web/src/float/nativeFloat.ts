// iPhone アプリの中だけで使える「フロート表示」の窓口。
// 小窓はアプリ側（ios/App/ClockPip.swift）が iPhone 本体のピクチャ・イン・ピクチャで出す。
// Web の動画の小窓は、アプリを裏に回すと画面の処理が止まり、時計も止まるおそれがあるため使わない。
import { currentZone } from '../timeZone';
import type { Appearance, DisplayMode, HourFormat } from '../appearance/appearance';
import { type AnalogLayers, analogLayers, layersKey } from '../clock/analogLayers';
import type { FloatSnapshot } from '../time';
import { type GlyphSet, digitGlyphs, glyphsKey } from './glyphs';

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
  display: DisplayMode;
  hourFormat: HourFormat;
  /** 時刻の地域（IANA の名前。web/src/timeZone.ts） */
  timeZone: string;
  /** アナログのとき、どの部品の画像で描くか。画像そのもの（analog）は変わったときだけ送る */
  analogKey: string;
  analog?: AnalogLayers;
  /** デジタルのとき、どの字の画像で描くか。画像そのもの（glyphs）は変わったときだけ送る */
  glyphsKey: string;
  glyphs?: GlyphSet;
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
  display: a.display,
  hourFormat: a.hourFormat,
  timeZone: currentZone(),
  analogKey: a.display === 'analog' ? layersKey(a) : '',
  glyphsKey: a.display === 'digital' ? glyphsKey(a) : '',
});

export function parseFloatState(value: unknown): 'open' | 'closed' {
  if (value === 'open' || value === 'closed') return value;
  throw new Error(`アプリから想定外の答えが返りました: ${String(value)}`);
}

export class NativeFloat {
  /** アプリに送り済みの部品の画像（同じ物は送り直さない） */
  private sentKey = '';
  /** アプリに送り済みの字の画像 */
  private sentGlyphsKey = '';

  private constructor(
    private readonly handler: ReplyHandler,
    private readonly doc: Document,
    private readonly makeGlyphs: (doc: Document, a: Appearance) => Promise<GlyphSet>,
  ) {}

  /** アプリの中で、この端末が小窓に対応しているときだけ返す。ブラウザでは null */
  static find(win: Window, makeGlyphs = digitGlyphs): NativeFloat | null {
    const handler = (win as Window & { webkit?: { messageHandlers?: { onsecFloat?: ReplyHandler } } }).webkit?.messageHandlers
      ?.onsecFloat;
    return handler ? new NativeFloat(handler, win.document, makeGlyphs) : null;
  }

  /**
   * 開いていれば閉じ、閉じていれば開く。開いた後の状態を返す。
   * 時刻は部品の画像を作り終えてから取る（作っている間に時刻が古くならないように）
   */
  async toggle(snapshot: () => FloatSnapshot, a: Appearance): Promise<'open' | 'closed'> {
    const params = await this.build(snapshot, a, true);
    return parseFloatState(await this.handler.postMessage({ action: 'toggle', params }));
  }

  /** 時刻や見た目が変わったら知らせる（小窓が閉じていても、次に開くときのために覚えておく） */
  async update(snapshot: () => FloatSnapshot, a: Appearance): Promise<void> {
    const params = await this.build(snapshot, a, false);
    await this.handler.postMessage({ action: 'update', params });
  }

  private async build(snapshot: () => FloatSnapshot, a: Appearance, always: boolean): Promise<NativeFloatParams> {
    const layers = a.display === 'analog' ? await analogLayers(this.doc, a) : null;
    const wantGlyphs = a.display === 'digital' && (always || glyphsKey(a) !== this.sentGlyphsKey);
    const glyphs = wantGlyphs ? await this.makeGlyphs(this.doc, a) : null;
    const p = nativeFloatParams(snapshot(), a);
    if (layers && (always || layers.key !== this.sentKey)) {
      p.analog = layers;
      this.sentKey = layers.key;
    }
    if (glyphs) {
      p.glyphs = glyphs;
      this.sentGlyphsKey = glyphs.key;
    }
    return p;
  }
}
