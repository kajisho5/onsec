// フロート表示（iPhone 本体の小窓）のデジタルの数字を、画面と同じ書体で描くための「字の画像」。
// 小窓の絵はアプリ側（ios/App/ClockPip.swift）が描くが、アプリ側からは画面で選んだ書体
// （同梱の Web フォントや、読み込んだ書体ファイル）を使えない。
// そこで画面側が、選んだ書体・太さ・色で 0〜9・「:」・「-」を1字ずつ画像にして渡し、アプリ側は並べるだけにする。
import { type Appearance, type HourFormat, fontFamily } from '../appearance/appearance';
import { ensureFileFont } from '../appearance/apply';
import { ensureBundledFont } from '../appearance/fontLoader';

/** 字の画像の高さの元にする文字の大きさ（px）。小窓の絵（600×200）で縮めて使う */
const FONT_PX = 160;
/** AM/PM・午前/午後の書体（画面の小窓の時計と同じ） */
const PERIOD_FAMILY = `"Inter Variable", "Noto Sans JP Variable", sans-serif`;
const CHARS = '0123456789:-';

export type GlyphSet = {
  /** 見た目が同じなら同じ値。同じ物は送り直さない */
  key: string;
  /** すべての字の画像の高さ（px）。字の並びの基準線は、上からこの値の baseline の位置 */
  height: number;
  baseline: number;
  /** ふだんの字（数字と「-」は数字の色、「:」は区切りの色）。値は PNG の data: URL */
  normal: Record<string, string>;
  /** 更新が止まったときの字（すべて止まった色） */
  stopped: Record<string, string>;
  /** AM/PM・午前/午後（補足の色）。24時間表示のときは空 */
  period: Record<string, string>;
  /** period の画像の高さと基準線（px） */
  periodHeight: number;
  periodBaseline: number;
};

export const glyphsKey = (a: Appearance): string =>
  [JSON.stringify(a.font), a.weight, a.digit, a.separator, a.stop, a.sub, a.hourFormat].join('|');

const periodsOf = (f: HourFormat): string[] => (f === 'h12en' ? ['AM', 'PM'] : f === 'h12ja' ? ['午前', '午後'] : []);

/** 字の画像を作る。書体を読み込み終えてから描く（読み込み前に描くと別の書体になる） */
export async function digitGlyphs(doc: Document, a: Appearance): Promise<GlyphSet> {
  const fam = fontFamily(a.font);
  const font = `${a.weight} ${FONT_PX}px ${fam}`;
  const periodPx = Math.round(FONT_PX * 0.3);
  const periodFont = `600 ${periodPx}px ${PERIOD_FAMILY}`;
  const periods = periodsOf(a.hourFormat);
  // 選んだ書体がまだ読み込まれていなければ読み込む（画面と同じ読み込み方）
  const win = doc.defaultView;
  if (!win) throw new Error('字の画像を作れません（画面がありません）');
  if (a.font.kind === 'bundled') await ensureBundledFont(win, a.font.name);
  await ensureFileFont(win, a);
  await doc.fonts.load(font, CHARS);
  if (periods.length) await doc.fonts.load(periodFont, periods.join(''));

  const canvas = doc.createElement('canvas');
  const c = canvas.getContext('2d');
  if (!c) throw new Error('字の画像を作れません（canvas が使えません）');

  // 数字の幅は一番広い数字にそろえる（秒が変わるたびに横に揺れないように）。上下はすべての字が入る高さにそろえる
  c.font = font;
  let digitW = 0;
  let ascent = 0;
  let descent = 0;
  for (const ch of CHARS) {
    const m = c.measureText(ch);
    if (ch >= '0' && ch <= '9') digitW = Math.max(digitW, m.width);
    ascent = Math.max(ascent, m.actualBoundingBoxAscent);
    descent = Math.max(descent, m.actualBoundingBoxDescent);
  }
  const pad = Math.ceil(FONT_PX * 0.04);
  const height = Math.ceil(ascent + descent) + pad * 2;
  const baseline = Math.ceil(ascent) + pad;

  const draw = (ch: string, color: string): string => {
    c.font = font;
    const w = ch >= '0' && ch <= '9' ? digitW : Math.max(c.measureText(ch).width, FONT_PX * 0.2);
    canvas.width = Math.ceil(w);
    canvas.height = height;
    c.font = font;
    c.fillStyle = color;
    c.textAlign = 'center';
    c.textBaseline = 'alphabetic';
    c.fillText(ch, canvas.width / 2, baseline);
    return canvas.toDataURL('image/png');
  };
  const normal: Record<string, string> = {};
  const stopped: Record<string, string> = {};
  for (const ch of CHARS) {
    normal[ch] = draw(ch, ch === ':' ? a.separator : a.digit);
    stopped[ch] = draw(ch, a.stop);
  }

  const period: Record<string, string> = {};
  let periodHeight = 0;
  let periodBaseline = 0;
  if (periods.length) {
    c.font = periodFont;
    let pa = 0;
    let pd = 0;
    for (const s of periods) {
      const m = c.measureText(s);
      pa = Math.max(pa, m.actualBoundingBoxAscent);
      pd = Math.max(pd, m.actualBoundingBoxDescent);
    }
    const pp = Math.ceil(periodPx * 0.1);
    periodHeight = Math.ceil(pa + pd) + pp * 2;
    periodBaseline = Math.ceil(pa) + pp;
    for (const s of periods) {
      c.font = periodFont;
      canvas.width = Math.ceil(c.measureText(s).width) + pp * 2;
      canvas.height = periodHeight;
      c.font = periodFont;
      c.fillStyle = a.sub;
      c.textAlign = 'left';
      c.textBaseline = 'alphabetic';
      c.fillText(s, pp, periodBaseline);
      period[s] = canvas.toDataURL('image/png');
    }
  }
  return { key: glyphsKey(a), height, baseline, normal, stopped, period, periodHeight, periodBaseline };
}
