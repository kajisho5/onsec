// 時計の画面（メイン画面とフロート表示で共通）。
// 表示する window ごとに自分の requestAnimationFrame で回すので、
// 元のタブが裏に回ってもフロート表示の小窓は止まらない。
import type { AnalogFaceId, DisplayMode, HourFormat, SecondMotion, Transition } from '../appearance/appearance';
import type { TimeService } from '../time';
import { type BatteryReading, isLow, percent } from '../battery';
import { AnalogClock } from './analog';
import { L } from '../i18n';
import { currentZone, zoneLabel } from '../timeZone';
import { dateLabel, errorLabel, hourParts, pad2, sinceLabel, timeLabel, toZoned } from './format';
import { animateDigit } from './transition';

export type ClockViewOptions = { compact: boolean };

/** 表示の形（デジタル／アナログ）と時刻の表し方 */
export type ClockLook = { display: DisplayMode; analogFace: AnalogFaceId; secondMotion: SecondMotion; hourFormat: HourFormat };

/** AM/PM・午前/午後の幅（数字の大きさに対する割合。文字は 0.3em で、数字との間を少しあける） */
const PERIOD_EM = { h24: 0, h12en: 0.66, h12ja: 0.86 } as const;

/** 縦長の画面（高さが幅の 1.15倍より大きい）では、時:分を上に小さく、秒を下に大きく出す */
const PORTRAIT_RATIO = 1.15;
/** 縦長のとき、時:分の大きさは秒の 0.45倍まで */
const HM_TO_SEC = 0.45;

type DigitCell = { cell: HTMLElement; cur: HTMLElement; old: HTMLElement; anims: Animation[] };

function el<K extends keyof HTMLElementTagNameMap>(doc: Document, tag: K, cls: string, text = ''): HTMLElementTagNameMap[K] {
  const e = doc.createElement(tag);
  e.className = cls;
  if (text) e.textContent = text;
  return e;
}

const SVG_NS = 'http://www.w3.org/2000/svg';
/** 電池の絵。中の棒の長さが残量。充電中は稲妻を重ねる */
function batteryIcon(doc: Document, r: BatteryReading): SVGSVGElement {
  const svg = doc.createElementNS(SVG_NS, 'svg');
  svg.setAttribute('viewBox', '0 0 26 13');
  svg.setAttribute('class', 'batt-icon');
  svg.setAttribute('aria-hidden', 'true');
  const add = (tag: string, attrs: Record<string, string | number>) => {
    const e = doc.createElementNS(SVG_NS, tag);
    for (const [k, v] of Object.entries(attrs)) e.setAttribute(k, String(v));
    svg.append(e);
  };
  add('rect', { x: 0.75, y: 0.75, width: 21.5, height: 11.5, rx: 3, fill: 'none', stroke: 'currentColor', 'stroke-width': 1.5, opacity: 0.6 });
  add('rect', { x: 23.5, y: 4, width: 2, height: 5, rx: 1, fill: 'currentColor', opacity: 0.6 });
  add('rect', { x: 2.5, y: 2.5, width: Math.max(1.5, 18 * r.level).toFixed(2), height: 8, rx: 1.5, fill: 'currentColor' });
  if (r.charging) add('path', { d: 'M12.6 1.6 8.4 7h3l-1 4.4L14.6 6h-3z', fill: 'var(--bg)', stroke: 'currentColor', 'stroke-width': 0.8 });
  return svg;
}

export class ClockView {
  readonly root: HTMLElement;
  private readonly date: HTMLElement;
  private readonly tz: HTMLElement;
  /** 今描いている時刻の地域（変わったら地域の呼び名を描き直す） */
  private zone = '';
  private readonly batt: HTMLElement;
  private readonly battLow: HTMLElement;
  private readonly face: HTMLElement;
  private readonly hm: HTMLElement;
  private readonly period: HTMLElement;
  private readonly analog: AnalogClock;
  private look: ClockLook = { display: 'digital', analogFace: 'countdown', secondMotion: 'tick', hourFormat: 'h24' };
  /** 時の桁数（12時間表示で 1〜9 時のときは1桁） */
  private hourDigits = 2;
  private readonly digits: DigitCell[] = [];
  private transition: Transition = 'instant';
  private readonly reduceMotion: MediaQueryList;
  private readonly mark: HTMLElement;
  private readonly text: HTMLElement;
  private readonly right: HTMLElement;
  private readonly resync: HTMLButtonElement;
  private lastText = '';
  private lastStatusKey = '';
  private raf = 0;
  private stopped = false;
  private ro: ResizeObserver;
  private metrics = { digitEm: 0.62, sepEm: 0.3 };

  constructor(
    private readonly win: Window,
    parent: HTMLElement,
    private readonly time: TimeService,
    private readonly opt: ClockViewOptions,
  ) {
    const doc = win.document;
    this.root = el(doc, 'div', `clock${opt.compact ? ' compact' : ''}`);
    const top = el(doc, 'div', 'clock-top');
    this.date = el(doc, 'span', 'clock-date');
    this.batt = el(doc, 'span', 'batt');
    this.batt.hidden = true;
    this.tz = el(doc, 'span', 'clock-tz', '');
    top.append(this.date, this.tz, this.batt);
    // 電池が少ないときは、タップしなくても右上に出す
    this.battLow = el(doc, 'div', 'batt-low');
    this.battLow.setAttribute('role', 'status');
    this.battLow.hidden = true;
    this.face = el(doc, 'div', 'clock-face');
    this.face.setAttribute('role', 'timer');
    this.face.setAttribute('aria-live', 'off');
    // 時:分 と 秒 を分けておく（縦長の画面では2段にする）
    this.hm = el(doc, 'span', 'hm');
    this.period = el(doc, 'span', 'period');
    this.hm.append(this.period);
    const ss = el(doc, 'span', 'ss');
    const digit = (parent: HTMLElement) => {
      const cell = el(doc, 'span', 'dg');
      const cur = el(doc, 'span', 'cur', '0');
      const old = el(doc, 'span', 'old');
      old.setAttribute('aria-hidden', 'true');
      cell.append(cur, old);
      parent.append(cell);
      this.digits.push({ cell, cur, old, anims: [] });
    };
    digit(this.hm);
    digit(this.hm);
    this.hm.append(el(doc, 'span', 'sep', ':'));
    digit(this.hm);
    digit(this.hm);
    digit(ss);
    digit(ss);
    this.face.append(this.hm, el(doc, 'span', 'sep sep-s', ':'), ss);
    this.analog = new AnalogClock(doc);
    this.analog.setFace(this.look.analogFace);
    this.face.append(this.analog.svg);
    this.root.dataset.display = this.look.display;
    this.reduceMotion = win.matchMedia('(prefers-reduced-motion: reduce)');
    const st = el(doc, 'div', 'clock-status');
    this.mark = el(doc, 'span', 'mark');
    this.mark.setAttribute('aria-hidden', 'true');
    this.text = el(doc, 'span', 'st-text');
    this.right = el(doc, 'span', 'st-right');
    this.resync = el(doc, 'button', 'btn resync', L('いま同期', 'Sync now'));
    this.resync.type = 'button';
    this.resync.addEventListener('click', () => void this.time.sync());
    st.append(this.mark, this.text, el(doc, 'span', 'st-sp'), this.right, this.resync);
    this.root.append(top, this.face, st, this.battLow);
    parent.append(this.root);
    this.ro = new (win as Window & typeof globalThis).ResizeObserver(() => this.fit());
    this.ro.observe(this.root);
    this.loop();
  }

  /** デジタル／アナログ、文字盤、秒針の動き、時刻の表し方 */
  /** 電池の残量を出す。null なら出さない */
  setBattery(r: BatteryReading | null): void {
    this.batt.hidden = r === null;
    const low = r !== null && isLow(r);
    this.battLow.hidden = !low;
    if (!r) return;
    const pct = percent(r);
    this.batt.classList.toggle('low', low);
    this.batt.replaceChildren(batteryIcon(this.batt.ownerDocument, r), `${pct}%`);
    this.batt.setAttribute('aria-label', L(`電池 ${pct}%${r.charging ? '、充電中' : ''}`, `Battery ${pct}%${r.charging ? ', charging' : ''}`));
    if (low) this.battLow.replaceChildren(el(this.batt.ownerDocument, 'span', 'mk', '▲'), batteryIcon(this.batt.ownerDocument, r), L(`電池 ${pct}%`, `Battery ${pct}%`));
  }

  setLook(look: ClockLook): void {
    this.look = look;
    this.root.dataset.display = look.display;
    this.analog.setFace(look.analogFace);
    this.lastText = '';
    this.render();
    this.fit();
  }

  /** 数字の切り替わり方。端末で「視差効果を減らす」がオンなら、常に瞬時にする */
  setTransition(t: Transition): void {
    this.transition = t;
    this.root.dataset.tr = t;
  }

  /** 書体が変わったら、数字1文字と「:」の幅を測り直す（数字ごとの幅の違いで揺れないように） */
  async remeasure(family: string, weight: number): Promise<void> {
    const doc = this.win.document;
    try {
      await doc.fonts.load(`${weight} 100px ${family}`, '0123456789:');
    } catch (e) {
      console.warn('書体の読み込みに失敗しました:', e);
    }
    // 実際の表示と同じ設定（桁そろえ tnum を含む）で1文字ずつ測る
    const probe = doc.createElement('span');
    probe.style.cssText = `position:absolute;visibility:hidden;white-space:pre;font-size:100px;font-feature-settings:"tnum" 1,"lnum" 1;font-family:${family};font-weight:${weight}`;
    this.root.append(probe);
    let w = 0;
    for (const c of '0123456789') {
      probe.textContent = c;
      w = Math.max(w, probe.getBoundingClientRect().width);
    }
    probe.style.fontWeight = '400';
    probe.textContent = ':';
    const sep = probe.getBoundingClientRect().width;
    probe.remove();
    if (w <= 0) return;
    this.metrics = { digitEm: w / 100, sepEm: Math.max(sep / 100, 0.2) };
    this.root.style.setProperty('--digit-w', `${this.metrics.digitEm}em`);
    this.root.style.setProperty('--sep-w', `${this.metrics.sepEm}em`);
    this.fit();
  }

  /** 数字を枠いっぱいの大きさにする。縦長なら2段 */
  private fit(): void {
    const faceBox = this.face.getBoundingClientRect();
    const rootBox = this.root.getBoundingClientRect();
    const { digitEm: d, sepEm: s } = this.metrics;
    const pe = PERIOD_EM[this.look.hourFormat];
    // 12時間表示は、時が1桁でも2桁ぶんの幅で大きさを決める（1時〜9時台だけ数字が大きくなるのを防ぐ）
    const hd = this.look.hourFormat === 'h24' ? this.hourDigits : 2;
    const portrait = rootBox.height > rootBox.width * PORTRAIT_RATIO;
    this.root.dataset.layout = portrait ? 'portrait' : 'landscape';
    const availH = faceBox.height;
    if (portrait) {
      const availW = rootBox.width * 0.94;
      if (availW <= 0 || availH <= 0) return;
      let sec = availW / (2 * d);
      let hm = Math.min(availW / ((2 + hd) * d + s + pe), sec * HM_TO_SEC);
      const gap = sec * 0.04;
      const total = hm + gap + sec;
      if (total > availH * 0.98) {
        const k = (availH * 0.98) / total;
        sec *= k;
        hm *= k;
      }
      this.face.style.fontSize = `${Math.max(8, Math.floor(sec))}px`;
      this.hm.style.fontSize = `${Math.max(8, Math.floor(hm))}px`;
      this.face.style.gap = `${Math.floor(gap)}px`;
    } else {
      const availW = rootBox.width * (this.opt.compact ? 0.92 : 0.9);
      if (availW <= 0 || availH <= 0) return;
      const size = Math.min(availW / (d * (4 + hd) + s * 2 + pe), availH / 1.05);
      this.face.style.fontSize = `${Math.max(8, Math.floor(size))}px`;
      this.hm.style.fontSize = '';
      this.face.style.gap = '';
    }
  }

  private loop = (): void => {
    if (this.stopped) return;
    this.render();
    this.raf = this.win.requestAnimationFrame(this.loop);
  };

  private render(): void {
    const now = this.time.now();
    const zone = currentZone();
    const p = toZoned(now, zone);
    if (zone !== this.zone) {
      this.zone = zone;
      this.tz.textContent = zoneLabel(zone, now);
      this.lastText = '';
    }
    if (this.look.display === 'analog') {
      const ms = ((Math.floor(now) % 1000) + 1000) % 1000;
      this.analog.update(p, ms, this.look.secondMotion, this.look.hourFormat, this.time.status().kind !== 'unsynced');
    }
    const t = timeLabel(p, this.look.hourFormat);
    if (t !== this.lastText) {
      const firstPaint = this.lastText === '';
      const { hour, period } = hourParts(p.h, this.look.hourFormat);
      const s = `${hour.padStart(2, ' ')}${pad2(p.mi)}${pad2(p.s)}`;
      const tr = this.reduceMotion.matches ? 'instant' : this.transition;
      const first = this.lastText === '';
      // 12時間表示で時が1桁のときは、先頭の桁を詰める（幅が変わるので大きさを合わせ直す）
      const hd = hour.length;
      this.digits[0]!.cell.hidden = hd === 1;
      this.period.textContent = period;
      this.period.hidden = period === '';
      if (hd !== this.hourDigits) {
        this.hourDigits = hd;
        this.fit();
      }
      for (let i = 0; i < 6; i++) {
        const dc = this.digits[i]!;
        const next = s[i]!;
        const prev = dc.cur.textContent ?? '';
        if (prev === next) continue;
        dc.cur.textContent = next;
        if (!first) animateDigit(dc, prev, tr);
      }
      this.face.setAttribute('aria-label', `${this.tz.textContent} ${spokenTime(p.h, p.mi, p.s, Number(hour), this.look.hourFormat)}`);
      if (firstPaint) this.tz.textContent = zoneLabel(zone, now);
      this.lastText = t;
      this.date.textContent = dateLabel(p);
      this.renderStatus();
    }
  }

  /** 同期の状態の1行。正常は無色、手を出す必要があるときだけ色と形を付ける */
  renderStatus(): void {
    const st = this.time.status();
    const c = this.opt.compact;
    let kind: string;
    let text: string;
    let right = '';
    switch (st.kind) {
      case 'first':
        kind = 'ok';
        text = L('時刻サーバーに問い合わせ中', 'Asking the time server');
        break;
      case 'unsynced':
        kind = 'stop';
        text = c ? L('未同期（端末の時計）', 'Not synced (device clock)') : L('未同期：この端末の時計をそのまま表示しています', 'Not synced: showing this device’s own clock');
        break;
      case 'synced': {
        kind = 'ok';
        text = c ? L(`同期済み ${errorLabel(st.errorMs)}`, `Synced ${errorLabel(st.errorMs)}`) : L(`時刻サーバーと同期済み　誤差 ${errorLabel(st.errorMs)}`, `Synced with the time server   error ${errorLabel(st.errorMs)}`);
        const at = this.time.lastSyncAt();
        if (at !== null) right = L(`${timeLabel(toZoned(at, currentZone()), this.look.hourFormat)} に同期`, `Synced at ${timeLabel(toZoned(at, currentZone()), this.look.hourFormat)}`);
        break;
      }
      case 'stale':
        kind = 'warn';
        if (st.reason === 'old')
          text = c
            ? L(`同期が${sinceLabel(st.sinceMs)}止まっています`, `No sync for ${sinceLabel(st.sinceMs)}`)
            : L(`同期が${sinceLabel(st.sinceMs)}止まっています。最大 ${errorLabel(st.errorMs)} ずれている可能性`, `No sync for ${sinceLabel(st.sinceMs)}. May be off by up to ${errorLabel(st.errorMs)}`);
        else text = c ? L(`誤差 ${errorLabel(st.errorMs)}（回線が遅い）`, `Error ${errorLabel(st.errorMs)} (slow network)`) : L(`回線が遅く、誤差が ${errorLabel(st.errorMs)} あります`, `Slow network: error ${errorLabel(st.errorMs)}`);
        break;
    }
    if (this.time.syncing && st.kind !== 'first') right = L('同期中…', 'Syncing…');
    const key = `${kind}|${text}|${right}`;
    if (key === this.lastStatusKey) return;
    this.lastStatusKey = key;
    this.root.dataset.status = kind;
    this.text.textContent = text;
    this.right.textContent = right;
    this.resync.hidden = kind === 'ok';
    this.resync.disabled = this.time.syncing;
  }

  destroy(): void {
    this.stopped = true;
    this.win.cancelAnimationFrame(this.raf);
    this.ro.disconnect();
    this.root.remove();
  }
}

/** 読み上げ用の時刻 */
function spokenTime(h: number, mi: number, s: number, hour12: number, f: 'h24' | 'h12en' | 'h12ja'): string {
  if (f === 'h24') return L(`${h}時${mi}分${s}秒`, `${h}:${String(mi).padStart(2, '0')}:${String(s).padStart(2, '0')}`);
  return L(`${h >= 12 ? '午後' : '午前'}${hour12}時${mi}分${s}秒`, `${hour12}:${String(mi).padStart(2, '0')}:${String(s).padStart(2, '0')} ${h >= 12 ? 'PM' : 'AM'}`);
}
