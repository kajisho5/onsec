// アナログ時計の文字盤12種類。座標は中心が (0,0)、半径 150 の正方形（viewBox -150 -150 300 300）。
// 色は CSS の変数で決まる：--digit（針・主な数字）、--sep（目盛り）、--sub（細かい目盛り・小さな文字）。
// 針は真上（12時）を向いた形で描き、角度は analog.ts が回す。
import { L } from '../i18n';
import type { AnalogFaceId } from '../appearance/appearance';

export type SecondStyle =
  | 'hand' // 秒針
  | 'dots' // 外周の60個の点が満ちていく
  | 'dot' // 外周を1つの点が回る
  | 'sector' // 12時から今の秒まで扇形が広がる
  | 'lit'; // 文字盤の点・目盛りが、12時から今の秒まで光る（実物風。光った文字盤の画像 dialOn を重ねる）

export type FaceDef = {
  id: AnalogFaceId;
  label: string;
  /** 動かない文字盤（目盛り・数字） */
  dial: string;
  hour: string;
  minute: string;
  second: string;
  secondStyle: SecondStyle;
  /** 24時間で1周する時針 */
  h24?: boolean;
  /** 文字盤の下にデジタルの時刻を出す（y 座標と文字の大きさ） */
  digital?: { y: number; size: number };
  /** 中心の丸 */
  cap: string;
  /**
   * 実物風（Blender で描いた画像の文字盤。scripts/blender/faces.py）。画像は web/public/faces/<dir>/ に置く。
   * 色の設定は効かない。針の影はアプリ側で付ける
   */
  photo?: { dir: string; dialOn: boolean };
};

/** 実物風の文字盤の画像の住所 */
export const photoUrl = (dir: string, part: string): string => `/faces/${dir}/${part}.webp`;
const photoImage = (dir: string, part: string) =>
  `<image href="${photoUrl(dir, part)}" x="-150" y="-150" width="300" height="300"/>`;

/** 実物風の文字盤。文字盤・針・中心の軸を1枚ずつの画像にして、針だけを回す */
function photoFace(id: AnalogFaceId, label: string, dir: string, second: 'hand' | 'lit'): FaceDef {
  return {
    id,
    label,
    dial: photoImage(dir, 'dial'),
    hour: photoImage(dir, 'hour'),
    minute: photoImage(dir, 'minute'),
    second: second === 'hand' ? photoImage(dir, 'second') : '',
    secondStyle: second,
    cap: photoImage(dir, 'cap'),
    photo: { dir, dialOn: second === 'lit' },
  };
}

const rad = (deg: number) => (deg * Math.PI) / 180;
const at = (deg: number, r: number) => ({ x: +(r * Math.sin(rad(deg))).toFixed(2), y: +(-r * Math.cos(rad(deg))).toFixed(2) });

/** 60本の目盛り。5本ごとに太く長い */
function ticks(o: { r: number; major: number; minor: number; mw: number; nw: number; minorColor?: string; skipMinor?: boolean }): string {
  let s = '';
  for (let i = 0; i < 60; i++) {
    const big = i % 5 === 0;
    if (!big && o.skipMinor) continue;
    const len = big ? o.major : o.minor;
    s += `<line x1="0" y1="${-o.r}" x2="0" y2="${-o.r + len}" stroke="var(${big ? '--sep' : (o.minorColor ?? '--sub')})" stroke-width="${big ? o.mw : o.nw}" transform="rotate(${i * 6})"/>`;
  }
  return s;
}

function labels(texts: string[], r: number, size: number, opt: { weight?: number; color?: string; first?: string } = {}): string {
  const step = 360 / texts.length;
  return texts
    .map((t, i) => {
      const p = at(i * step, r);
      const color = i === 0 && opt.first ? opt.first : (opt.color ?? '--digit');
      return `<text x="${p.x}" y="${p.y}" fill="var(${color})" font-size="${size}" font-weight="${opt.weight ?? 500}" text-anchor="middle" dominant-baseline="central">${t}</text>`;
    })
    .join('');
}

/** 棒の針（中心から len、反対側に tail） */
const bar = (len: number, w: number, color = '--digit', tail = 0, cap: 'butt' | 'round' = 'butt') =>
  `<line x1="0" y1="${tail}" x2="0" y2="${-len}" stroke="var(${color})" stroke-width="${w}" stroke-linecap="${cap}"/>`;
/** 先が細くなる針 */
const sword = (len: number, w: number, color = '--digit', fill = true) =>
  `<path d="M ${-w / 2} 8 L ${-w / 2} ${-len * 0.82} L 0 ${-len} L ${w / 2} ${-len * 0.82} L ${w / 2} 8 Z" ${fill ? `fill="var(${color})"` : `fill="none" stroke="var(${color})" stroke-width="2"`}/>`;
const dotCap = (r: number, color = '--digit') => `<circle r="${r}" fill="var(${color})"/>`;

const ROMAN = ['XII', 'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', 'XI'];
const ARABIC = ['12', '1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11'];
const SECONDS = Array.from({ length: 12 }, (_, i) => String(i * 5).padStart(2, '0'));

export const ANALOG_FACES: readonly FaceDef[] = [
  {
    id: 'station',
    label: L('駅・スタジオ', 'Station'),
    dial: Array.from({ length: 12 }, (_, i) => `<rect x="-3.5" y="-118" width="7" height="20" fill="var(--sep)" transform="rotate(${i * 30})"/>`).join(''),
    hour: bar(70, 11, '--digit', 12),
    minute: bar(104, 7, '--digit', 14),
    second: '',
    secondStyle: 'dots',
    cap: dotCap(8),
  },
  {
    id: 'countdown',
    label: L('秒読み', 'Countdown'),
    dial: ticks({ r: 140, major: 15, minor: 8, mw: 3, nw: 1.6 }) + labels(SECONDS, 108, 17, { color: '--sub', first: '--digit', weight: 600 }),
    hour: bar(50, 7, '--sep', 0, 'round'),
    minute: bar(74, 5, '--sep', 0, 'round'),
    second: bar(136, 4.5, '--digit', 28, 'round'),
    secondStyle: 'hand',
    cap: dotCap(8),
  },
  {
    id: 'minimal',
    label: L('ミニマル', 'Minimal'),
    dial: ticks({ r: 142, major: 18, minor: 6, mw: 3.5, nw: 1.5 }),
    hour: bar(76, 6, '--digit', 0, 'round'),
    minute: bar(116, 4, '--digit', 0, 'round'),
    second: bar(128, 1.8, '--sep', 26),
    secondStyle: 'hand',
    cap: `${dotCap(5)}<circle r="2.2" fill="var(--bg)"/>`,
  },
  {
    id: 'roman',
    label: L('ローマ数字', 'Roman'),
    dial: ticks({ r: 142, major: 8, minor: 4, mw: 2, nw: 1 }) + labels(ROMAN, 112, 22, { weight: 400 }),
    hour: sword(72, 9),
    minute: sword(110, 6),
    second: bar(126, 1.6, '--sep', 24),
    secondStyle: 'hand',
    cap: dotCap(6),
  },
  {
    id: 'numerals',
    label: L('数字', 'Numerals'),
    dial: ticks({ r: 142, major: 10, minor: 5, mw: 2.5, nw: 1.2 }) + labels(ARABIC, 110, 26, { weight: 600 }),
    hour: bar(70, 8, '--digit', 10, 'round'),
    minute: bar(106, 5, '--digit', 12, 'round'),
    second: bar(128, 2, '--sep', 26, 'round'),
    secondStyle: 'hand',
    cap: dotCap(7),
  },
  {
    id: 'bold',
    label: L('太い目盛り', 'Bold Ticks'),
    dial: Array.from({ length: 60 }, (_, i) =>
      i % 5 === 0
        ? `<rect x="-5" y="-142" width="10" height="34" fill="var(--sep)" transform="rotate(${i * 6})"/>`
        : `<rect x="-1.5" y="-142" width="3" height="12" fill="var(--sub)" transform="rotate(${i * 6})"/>`,
    ).join(''),
    hour: `<rect x="-7" y="-80" width="14" height="96" fill="var(--digit)"/>`,
    minute: `<rect x="-5" y="-124" width="10" height="142" fill="var(--digit)"/>`,
    second: bar(128, 2.5, '--sep', 30),
    secondStyle: 'hand',
    cap: dotCap(6),
  },
  {
    id: 'dotsec',
    label: L('秒の点', 'Second Dot'),
    dial: ticks({ r: 128, major: 12, minor: 0, mw: 3, nw: 0, skipMinor: true }) +
      Array.from({ length: 60 }, (_, i) => {
        const p = at(i * 6, 140);
        return `<circle cx="${p.x}" cy="${p.y}" r="1.6" fill="var(--sub)"/>`;
      }).join(''),
    hour: bar(64, 8, '--digit', 0, 'round'),
    minute: bar(100, 5, '--digit', 0, 'round'),
    second: '',
    secondStyle: 'dot',
    cap: dotCap(6),
  },
  {
    id: 'radar',
    label: L('秒の扇', 'Second Sector'),
    dial: ticks({ r: 142, major: 12, minor: 5, mw: 2.5, nw: 1.2 }),
    hour: bar(64, 8, '--digit', 0, 'round'),
    minute: bar(100, 5, '--digit', 0, 'round'),
    second: '',
    secondStyle: 'sector',
    cap: dotCap(6),
  },
  {
    id: 'quarter',
    label: L('12・3・6・9', '12·3·6·9'),
    dial: ticks({ r: 142, major: 10, minor: 4, mw: 2.5, nw: 1, skipMinor: false }) +
      labels(['12', '', '', '3', '', '', '6', '', '', '9', '', ''], 112, 34, { weight: 700 }),
    hour: bar(68, 9, '--digit', 0, 'round'),
    minute: bar(104, 6, '--digit', 0, 'round'),
    second: bar(126, 2, '--sep', 26, 'round'),
    secondStyle: 'hand',
    cap: dotCap(7),
  },
  {
    id: 'h24',
    label: L('24時間', '24-Hour'),
    dial: ticks({ r: 142, major: 10, minor: 5, mw: 2.5, nw: 1.2 }) +
      labels(Array.from({ length: 24 }, (_, i) => (i % 2 === 0 ? String(i) : '·')), 114, 17, { weight: 600 }),
    hour: sword(70, 10),
    minute: bar(108, 4, '--digit', 12, 'round'),
    second: bar(130, 1.8, '--sep', 26),
    secondStyle: 'hand',
    h24: true,
    cap: dotCap(6),
  },
  {
    id: 'dual',
    label: L('デジタル併記', 'With Digital'),
    dial: ticks({ r: 142, major: 14, minor: 6, mw: 3, nw: 1.4 }),
    hour: bar(66, 7, '--digit', 0, 'round'),
    minute: bar(104, 4.5, '--digit', 0, 'round'),
    second: bar(128, 2, '--sep', 24, 'round'),
    secondStyle: 'hand',
    digital: { y: 58, size: 24 },
    cap: dotCap(6),
  },
  {
    id: 'outline',
    label: L('線だけ', 'Lines Only'),
    dial: `<circle r="144" fill="none" stroke="var(--sep)" stroke-width="2"/>` + ticks({ r: 144, major: 14, minor: 0, mw: 2, nw: 0, skipMinor: true }),
    hour: sword(72, 12, '--digit', false),
    minute: sword(112, 9, '--digit', false),
    second: bar(132, 1.4, '--digit', 24),
    secondStyle: 'hand',
    cap: `<circle r="6" fill="var(--bg)" stroke="var(--digit)" stroke-width="2"/>`,
  },
  // 実物風（Blender で描いた画像）
  photoFace('photo-studio', L('スタジオ', 'Studio'), 'studio', 'lit'),
  photoFace('photo-steel', L('金属', 'Steel'), 'steel', 'hand'),
  photoFace('photo-glass', L('ガラスと光', 'Glass & Light'), 'glass', 'lit'),
];

export const analogFace = (id: AnalogFaceId): FaceDef => ANALOG_FACES.find((f) => f.id === id) ?? ANALOG_FACES[0]!;

/** 針の角度（度。12時が 0、時計回り）。tick なら秒は整数の秒だけ進む */
export function handAngles(
  p: { h: number; mi: number; s: number },
  ms: number,
  motion: 'tick' | 'sweep',
  h24 = false,
): { hour: number; minute: number; second: number } {
  const sec = motion === 'sweep' ? p.s + ms / 1000 : p.s;
  const min = p.mi + sec / 60;
  const hour = h24 ? (p.h + min / 60) * 15 : ((p.h % 12) + min / 60) * 30;
  return { hour, minute: min * 6, second: sec * 6 };
}
