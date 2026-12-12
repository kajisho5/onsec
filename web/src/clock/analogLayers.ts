// アナログ時計を「動かない部品の絵」に分ける。フロート表示（iPhone 本体の小窓・Safari の動画の小窓）で使う。
// 小窓の絵は、画面の処理が止まっても描き続けられるよう、アプリ側（ios/App/ClockPip.swift）や canvas が描く。
// 12種の文字盤をそれぞれ描き直さずに済むよう、文字盤と針を1枚ずつ画像にして渡し、受け取った側は回して重ねるだけにする。
import type { Appearance } from '../appearance/appearance';
import { type FaceDef, type SecondStyle, analogFace, photoUrl } from './analogFaces';

/** 外周を1つの点が回る秒（analog.ts と同じ形） */
export const SECOND_DOT = `<circle cx="0" cy="-140" r="6" fill="var(--digit)"/>`;

export type LayerColors = { digit: string; separator: string; sub: string; bg: string };

/** 文字盤の地の色（針の中心をくり抜いて見せる文字盤で使う） */
export const layerBg = (a: Appearance): string => (a.background.kind === 'color' ? a.background.color : a.bgColor);
const colorsOf = (a: Appearance): LayerColors => ({ digit: a.digit, separator: a.separator, sub: a.sub, bg: layerBg(a) });

/** 画像にした部品。どれも 300×300 の座標（中心が真ん中）で、針は12時を向いている */
export type AnalogLayerImages = {
  dial: string;
  hour: string;
  minute: string;
  second: string;
  cap: string;
  /** 点・目盛りがすべて光った文字盤（secondStyle が lit のときだけ） */
  dialOn?: string;
};

/** 部品の画像と、受け取った側が自分で描く物の決まり */
export type AnalogLayers = AnalogLayerImages & {
  key: string;
  secondStyle: SecondStyle;
  h24: boolean;
  /** 文字盤の下のデジタルの時刻（y 座標と文字の大きさ。300×300 の座標） */
  digitalY: number | null;
  digitalSize: number | null;
  /** 針に影を付ける（実物風の文字盤） */
  handShadow: boolean;
};

/** 画像の中の文字（数字の目盛り）の書体。画像にした SVG は画面の書体を読めないため、端末の書体にする */
const LAYER_FONT = `-apple-system, 'Helvetica Neue', Arial, sans-serif`;

/** 文字盤や針の SVG を、色を書き込んだ単独の SVG にする */
export function layerSvg(inner: string, c: LayerColors): string {
  const body = inner
    .replaceAll('var(--digit)', c.digit)
    .replaceAll('var(--sep)', c.separator)
    .replaceAll('var(--sub)', c.sub)
    .replaceAll('var(--bg)', c.bg);
  if (/var\(--/.test(body)) throw new Error('文字盤に、色を決めていない部分があります');
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="-150 -150 300 300" width="300" height="300" font-family="${LAYER_FONT}">${body}</svg>`;
}

/** 見た目が同じなら同じ値。部品の画像を作り直すか、相手に送り直すかを決めるのに使う */
export const layersKey = (a: Appearance): string => [a.analogFace, a.digit, a.separator, a.sub, layerBg(a)].join('|');

export function layerSources(face: FaceDef, c: LayerColors): AnalogLayerImages {
  const second = face.secondStyle === 'dot' ? SECOND_DOT : face.second;
  return {
    dial: layerSvg(face.dial, c),
    hour: layerSvg(face.hour, c),
    minute: layerSvg(face.minute, c),
    second: layerSvg(second, c),
    cap: layerSvg(face.cap, c),
  };
}

/** SVG を、1辺 px の PNG（data: URL）にする */
const rasterize = (doc: Document, svg: string, px: number): Promise<string> =>
  toPng(doc, `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`, px);

/**
 * 画像を、1辺 px の PNG（data: URL）にする。
 * 実物風の文字盤の画像も、受け取る側（iPhone アプリ）が PNG だけを読むので PNG にそろえる
 */
async function toPng(doc: Document, src: string, px: number): Promise<string> {
  const img = new Image();
  img.src = src;
  await img.decode();
  const canvas = doc.createElement('canvas');
  canvas.width = px;
  canvas.height = px;
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('絵を描く準備ができませんでした');
  ctx.drawImage(img, 0, 0, px, px);
  return canvas.toDataURL('image/png');
}

let cache: { key: string; px: number; layers: AnalogLayers } | null = null;

/** 今の見た目の部品を PNG にする（同じ見た目なら前に作った物を返す） */
export async function analogLayers(doc: Document, a: Appearance, px = 480): Promise<AnalogLayers> {
  const key = layersKey(a);
  if (cache && cache.key === key && cache.px === px) return cache.layers;
  const face = analogFace(a.analogFace);
  const images = face.photo ? await photoLayers(doc, face.photo, face.secondStyle, px) : await svgLayers(doc, face, colorsOf(a), px);
  const layers: AnalogLayers = {
    key,
    ...images,
    secondStyle: face.secondStyle,
    h24: face.h24 ?? false,
    digitalY: face.digital?.y ?? null,
    digitalSize: face.digital?.size ?? null,
    handShadow: face.photo !== undefined,
  };
  cache = { key, px, layers };
  return layers;
}

async function svgLayers(doc: Document, face: FaceDef, c: LayerColors, px: number): Promise<AnalogLayerImages> {
  const src = layerSources(face, c);
  const [dial, hour, minute, second, cap] = await Promise.all(
    [src.dial, src.hour, src.minute, src.second, src.cap].map((s) => rasterize(doc, s, px)),
  );
  return { dial: dial!, hour: hour!, minute: minute!, second: second!, cap: cap! };
}

/** 透明な 1 枚（秒針のない実物風の文字盤の second に入れる） */
const EMPTY_SVG = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1 1" width="1" height="1"/>`;

async function photoLayers(
  doc: Document,
  photo: NonNullable<FaceDef['photo']>,
  secondStyle: SecondStyle,
  px: number,
): Promise<AnalogLayerImages> {
  const load = (part: string) => toPng(doc, photoUrl(photo.dir, part), px);
  const [dial, hour, minute, cap] = await Promise.all(['dial', 'hour', 'minute', 'cap'].map(load));
  const second = secondStyle === 'hand' ? await load('second') : await rasterize(doc, EMPTY_SVG, px);
  const dialOn = photo.dialOn ? await load('dial-on') : undefined;
  return { dial: dial!, hour: hour!, minute: minute!, second, cap: cap!, ...(dialOn ? { dialOn } : {}) };
}
