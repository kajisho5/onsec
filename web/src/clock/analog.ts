// アナログ時計の描画。文字盤（analogFaces.ts）を SVG で置き、針の角度だけを毎回変える。
// 「1秒ごと」の秒針は、正しい秒が変わった瞬間に1目盛り進む（それ以外の時は角度を変えない）。
import { L } from '../i18n';
import type { AnalogFaceId, HourFormat, SecondMotion } from '../appearance/appearance';
import { type FaceDef, analogFace, handAngles, photoUrl } from './analogFaces';
import { SECOND_DOT } from './analogLayers';
import { type TimeParts, timeLabel } from './format';

const NS = 'http://www.w3.org/2000/svg';
/** 1画面に時計が何個あっても（見た目の一覧の見本など）、影や切り抜きの名前がぶつからないようにする */
let serial = 0;

export class AnalogClock {
  readonly svg: SVGSVGElement;
  private face: FaceDef | null = null;
  private hour!: SVGGElement;
  private minute!: SVGGElement;
  private second!: SVGGElement;
  private dots: SVGCircleElement[] = [];
  private sector: SVGPathElement | null = null;
  /** 光った文字盤を、12時から今の秒まで切り抜く形（secondStyle が lit の文字盤） */
  private litClip: SVGPathElement | null = null;
  private digital: SVGTextElement | null = null;
  private noSec!: SVGTextElement;
  private lastKey = '';

  constructor(private readonly doc: Document) {
    this.svg = doc.createElementNS(NS, 'svg');
    this.svg.setAttribute('class', 'analog');
    this.svg.setAttribute('viewBox', '-150 -150 300 300');
    this.svg.setAttribute('aria-hidden', 'true');
  }

  setFace(id: AnalogFaceId): void {
    if (this.face?.id === id) return;
    const f = analogFace(id);
    this.face = f;
    this.lastKey = '';
    const g = (inner: string, cls = '') => {
      const e = this.doc.createElementNS(NS, 'g');
      if (cls) e.setAttribute('class', cls);
      e.innerHTML = inner;
      return e;
    };
    this.svg.replaceChildren();
    this.dots = [];
    this.sector = null;
    this.litClip = null;
    this.digital = null;
    const uid = `analog${++serial}`;
    this.svg.append(g(f.dial, 'dial'));
    if (f.secondStyle === 'lit' && f.photo?.dialOn) {
      const defs = this.doc.createElementNS(NS, 'defs');
      const clip = this.doc.createElementNS(NS, 'clipPath');
      clip.id = `${uid}-lit`;
      this.litClip = this.doc.createElementNS(NS, 'path');
      clip.append(this.litClip);
      defs.append(clip);
      const on = g(`<image href="${photoUrl(f.photo.dir, 'dial-on')}" x="-150" y="-150" width="300" height="300"/>`, 'dial-on');
      on.setAttribute('clip-path', `url(#${clip.id})`);
      this.svg.append(defs, on);
    }
    if (f.secondStyle === 'dots') {
      const ring = this.doc.createElementNS(NS, 'g');
      ring.setAttribute('class', 'sec-ring');
      for (let i = 0; i < 60; i++) {
        const c = this.doc.createElementNS(NS, 'circle');
        const a = (i * 6 * Math.PI) / 180;
        c.setAttribute('cx', (136 * Math.sin(a)).toFixed(2));
        c.setAttribute('cy', (-136 * Math.cos(a)).toFixed(2));
        c.setAttribute('r', i % 5 === 0 ? '5' : '3.4');
        ring.append(c);
        this.dots.push(c);
      }
      this.svg.append(ring);
    }
    if (f.secondStyle === 'sector') {
      this.sector = this.doc.createElementNS(NS, 'path');
      this.sector.setAttribute('class', 'sec-sector');
      this.svg.append(this.sector);
    }
    if (f.digital) {
      this.digital = this.doc.createElementNS(NS, 'text');
      this.digital.setAttribute('class', 'analog-digital');
      this.digital.setAttribute('y', String(f.digital.y));
      this.digital.setAttribute('font-size', String(f.digital.size));
      this.digital.setAttribute('text-anchor', 'middle');
      this.svg.append(this.digital);
    }
    this.noSec = this.doc.createElementNS(NS, 'text');
    this.noSec.setAttribute('class', 'analog-nosec');
    this.noSec.setAttribute('y', f.digital ? '92' : '58');
    this.noSec.setAttribute('text-anchor', 'middle');
    this.noSec.textContent = L('-- 秒', '-- s');
    this.svg.append(this.noSec);
    this.hour = g(f.hour, 'hand-h');
    this.minute = g(f.minute, 'hand-m');
    this.second = g(f.second, 'hand-s');
    if (f.secondStyle === 'dot') {
      this.second.innerHTML = SECOND_DOT;
    }
    // 実物風の針には影を付ける。影の向きは針と一緒に回らないよう、回さない入れ物に付ける
    const hands = this.doc.createElementNS(NS, 'g');
    if (f.photo) {
      const defs = this.doc.createElementNS(NS, 'defs');
      defs.innerHTML = `<filter id="${uid}-shadow" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="${HAND_SHADOW.dx}" dy="${HAND_SHADOW.dy}" stdDeviation="${HAND_SHADOW.blur}" flood-color="#000" flood-opacity="${HAND_SHADOW.opacity}"/></filter>`;
      this.svg.append(defs);
      hands.setAttribute('filter', `url(#${uid}-shadow)`);
    }
    hands.append(this.hour, this.minute, this.second);
    this.svg.append(hands, g(f.cap, 'cap'));
  }

  /**
   * @param p 日本時間の時刻
   * @param ms その秒の中の経過（ミリ秒）
   * @param trustSeconds false なら秒を出さない（未同期：秒を信用させない）
   */
  update(p: TimeParts, ms: number, motion: SecondMotion, format: HourFormat, trustSeconds: boolean): void {
    const f = this.face;
    if (!f) return;
    const key = motion === 'sweep' ? `${p.s}.${ms}` : `${p.h}:${p.mi}:${p.s}`;
    const fullKey = `${key}|${trustSeconds}|${format}`;
    if (fullKey === this.lastKey) return;
    this.lastKey = fullKey;
    const a = handAngles(p, ms, motion, f.h24);
    this.hour.setAttribute('transform', `rotate(${a.hour.toFixed(3)})`);
    this.minute.setAttribute('transform', `rotate(${a.minute.toFixed(3)})`);
    this.second.setAttribute('transform', `rotate(${a.second.toFixed(3)})`);
    this.svg.dataset.nosec = String(!trustSeconds);
    if (this.dots.length) for (let i = 0; i < 60; i++) this.dots[i]!.classList.toggle('on', trustSeconds && i <= p.s);
    if (this.sector) this.sector.setAttribute('d', trustSeconds ? sectorPath(a.second) : '');
    if (this.litClip) this.litClip.setAttribute('d', trustSeconds ? litPath(p.s) : '');
    if (this.digital) {
      const t = timeLabel(p, format);
      this.digital.textContent = trustSeconds ? t : t.replace(/:\d\d(?=$| )/, ':--');
    }
  }
}

/** 実物風の針の影（文字盤の座標。右下へ落ちる） */
export const HAND_SHADOW = { dx: 1.6, dy: 2.4, blur: 2.2, opacity: 0.5 } as const;

/**
 * 光った文字盤を見せる範囲：12時の点から s 秒の点まで。点と点の間（前後 3 度）で切る。
 * 半径は文字盤の四隅まで届く大きさにする
 */
export function litPath(s: number): string {
  const r = 215;
  const pt = (d: number) => `${(r * Math.sin((d * Math.PI) / 180)).toFixed(2)} ${(-r * Math.cos((d * Math.PI) / 180)).toFixed(2)}`;
  // 59 秒は全部光る。始めと終わりが同じ点になる弧は描かれないので、円にする
  if (s >= 59) return `M 0 ${-r} A ${r} ${r} 0 1 1 0 ${r} A ${r} ${r} 0 1 1 0 ${-r} Z`;
  const from = -3;
  const to = s * 6 + 3;
  return `M 0 0 L ${pt(from)} A ${r} ${r} 0 ${to - from > 180 ? 1 : 0} 1 ${pt(to)} Z`;
}

/** 12時から deg 度までの扇形（半径 132） */
export function sectorPath(deg: number): string {
  if (deg <= 0) return '';
  const r = 132;
  if (deg >= 360) return `M 0 ${-r} A ${r} ${r} 0 1 1 0 ${r} A ${r} ${r} 0 1 1 0 ${-r} Z`;
  const x = (r * Math.sin((deg * Math.PI) / 180)).toFixed(2);
  const y = (-r * Math.cos((deg * Math.PI) / 180)).toFixed(2);
  return `M 0 0 L 0 ${-r} A ${r} ${r} 0 ${deg > 180 ? 1 : 0} 1 ${x} ${y} Z`;
}
