// 動画の小窓（Safari など）に出すアナログ時計の1枚。部品の画像（clock/analogLayers.ts）を回して重ねる。
// iPhone アプリの小窓は ios/App/ClockPip.swift が同じ並べ方で描く。直すときは両方を合わせる。
import { L } from '../i18n';
import type { HourFormat } from '../appearance/appearance';
import type { AnalogLayers } from '../clock/analogLayers';
import { handAngles } from '../clock/analogFaces';
import { HAND_SHADOW } from '../clock/analog';
import { type TimeParts, timeLabel } from '../clock/format';

/** 小窓の大きさ。文字盤だけの正方形（同期の状態の文は出さない） */
export const ANALOG_FRAME = { width: 480, height: 480 } as const;

export type AnalogImages = {
  dial: HTMLImageElement;
  hour: HTMLImageElement;
  minute: HTMLImageElement;
  second: HTMLImageElement;
  cap: HTMLImageElement;
  dialOn: HTMLImageElement | null;
};

export async function loadAnalogImages(l: AnalogLayers): Promise<AnalogImages> {
  const load = async (src: string) => {
    const img = new Image();
    img.src = src;
    await img.decode();
    return img;
  };
  const [dial, hour, minute, second, cap] = await Promise.all([l.dial, l.hour, l.minute, l.second, l.cap].map(load));
  const dialOn = l.dialOn ? await load(l.dialOn) : null;
  return { dial: dial!, hour: hour!, minute: minute!, second: second!, cap: cap!, dialOn };
}

export type AnalogFrameColors = { digit: string; sub: string; stop: string };

/**
 * 文字盤を正方形 side に描く。
 * @param trustSeconds false なら秒を出さず「-- 秒」（未同期：秒を信用させない。画面の時計と同じ決まり）
 */
export function drawAnalogDial(
  c: CanvasRenderingContext2D,
  side: number,
  l: AnalogLayers,
  img: AnalogImages,
  p: TimeParts,
  format: HourFormat,
  trustSeconds: boolean,
  col: AnalogFrameColors,
): void {
  const k = side / 300;
  c.save();
  c.drawImage(img.dial, 0, 0, side, side);
  c.translate(side / 2, side / 2);
  const a = handAngles(p, 0, 'tick', l.h24);
  if (l.secondStyle === 'dots') {
    for (let i = 0; i < 60; i++) {
      const on = trustSeconds && i <= p.s;
      const r = (i * 6 * Math.PI) / 180;
      c.globalAlpha = on ? 1 : 0.35;
      c.fillStyle = on ? col.digit : col.sub;
      c.beginPath();
      c.arc(136 * k * Math.sin(r), -136 * k * Math.cos(r), (i % 5 === 0 ? 5 : 3.4) * k, 0, Math.PI * 2);
      c.fill();
    }
    c.globalAlpha = 1;
  }
  if (l.secondStyle === 'lit' && trustSeconds && img.dialOn) {
    // 光った文字盤を、12時の点から今の秒の点まで（点と点の間で切る。analog.ts の litPath と同じ）
    c.save();
    c.beginPath();
    if (p.s >= 59) c.rect(-side / 2, -side / 2, side, side);
    else {
      c.moveTo(0, 0);
      c.arc(0, 0, side, -Math.PI / 2 - (3 * Math.PI) / 180, -Math.PI / 2 + ((p.s * 6 + 3) * Math.PI) / 180);
      c.closePath();
    }
    c.clip();
    c.drawImage(img.dialOn, -side / 2, -side / 2, side, side);
    c.restore();
  }
  if (l.secondStyle === 'sector' && trustSeconds && a.second > 0) {
    c.globalAlpha = 0.16;
    c.fillStyle = col.digit;
    c.beginPath();
    c.moveTo(0, 0);
    c.arc(0, 0, 132 * k, -Math.PI / 2, -Math.PI / 2 + (a.second * Math.PI) / 180);
    c.closePath();
    c.fill();
    c.globalAlpha = 1;
  }
  if (l.digitalY !== null && l.digitalSize !== null) {
    const t = timeLabel(p, format);
    c.fillStyle = col.sub;
    c.font = `500 ${l.digitalSize * k}px -apple-system, "Helvetica Neue", Arial, sans-serif`;
    c.textAlign = 'center';
    c.textBaseline = 'alphabetic';
    c.fillText(trustSeconds ? t : t.replace(/:\d\d(?=$| )/, ':--'), 0, l.digitalY * k);
  }
  if (!trustSeconds) {
    c.fillStyle = col.stop;
    c.font = `600 ${20 * k}px -apple-system, "Helvetica Neue", Arial, sans-serif`;
    c.textAlign = 'center';
    c.fillText(L('-- 秒', '-- s'), 0, (l.digitalY !== null ? 92 : 58) * k);
  }
  const hand = (im: HTMLImageElement, deg: number) => {
    c.save();
    if (l.handShadow) {
      // 影は回す前に決める（canvas の影は回転の影響を受けないので、いつも右下へ落ちる）
      c.shadowColor = `rgba(0,0,0,${HAND_SHADOW.opacity})`;
      c.shadowOffsetX = HAND_SHADOW.dx * k;
      c.shadowOffsetY = HAND_SHADOW.dy * k;
      c.shadowBlur = HAND_SHADOW.blur * 2 * k;
    }
    c.rotate((deg * Math.PI) / 180);
    c.drawImage(im, -side / 2, -side / 2, side, side);
    c.restore();
  };
  hand(img.hour, a.hour);
  hand(img.minute, a.minute);
  if (trustSeconds && (l.secondStyle === 'hand' || l.secondStyle === 'dot')) hand(img.second, a.second);
  c.drawImage(img.cap, -side / 2, -side / 2, side, side);
  c.restore();
}
