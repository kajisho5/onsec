// 動画の小窓（Safari など）に出すアナログ時計の1枚。部品の画像（clock/analogLayers.ts）を回して重ねる。
// iPhone アプリの小窓は ios/App/ClockPip.swift が同じ並べ方で描く。直すときは両方を合わせる。
import type { HourFormat } from '../appearance/appearance';
import type { AnalogLayers } from '../clock/analogLayers';
import { handAngles } from '../clock/analogFaces';
import { type JstParts, timeLabel } from '../clock/format';

/** 小窓の大きさ。上の正方形に文字盤、下に同期の状態の1行 */
export const ANALOG_FRAME = { width: 480, height: 560 } as const;

export type AnalogImages = { dial: HTMLImageElement; hour: HTMLImageElement; minute: HTMLImageElement; second: HTMLImageElement; cap: HTMLImageElement };

export async function loadAnalogImages(l: AnalogLayers): Promise<AnalogImages> {
  const load = async (src: string) => {
    const img = new Image();
    img.src = src;
    await img.decode();
    return img;
  };
  const [dial, hour, minute, second, cap] = await Promise.all([l.dial, l.hour, l.minute, l.second, l.cap].map(load));
  return { dial: dial!, hour: hour!, minute: minute!, second: second!, cap: cap! };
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
  p: JstParts,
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
    c.fillText('-- 秒', 0, (l.digitalY !== null ? 92 : 58) * k);
  }
  const hand = (im: HTMLImageElement, deg: number) => {
    c.save();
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
