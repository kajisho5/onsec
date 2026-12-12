// 時計の画面（メイン画面とフロート表示で共通）。
// 表示する window ごとに自分の requestAnimationFrame で回すので、
// 元のタブが裏に回ってもフロート表示の小窓は止まらない。
import type { TimeService } from '../time';
import { dateLabel, errorLabel, hms, pad2, sinceLabel, toJst } from './format';

export type ClockViewOptions = { compact: boolean };

function el<K extends keyof HTMLElementTagNameMap>(doc: Document, tag: K, cls: string, text = ''): HTMLElementTagNameMap[K] {
  const e = doc.createElement(tag);
  e.className = cls;
  if (text) e.textContent = text;
  return e;
}

export class ClockView {
  readonly root: HTMLElement;
  private readonly date: HTMLElement;
  private readonly face: HTMLElement;
  private readonly digits: HTMLElement[] = [];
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
    top.append(this.date, el(doc, 'span', 'clock-tz', '日本時間'));
    this.face = el(doc, 'div', 'clock-face');
    this.face.setAttribute('role', 'timer');
    this.face.setAttribute('aria-live', 'off');
    for (let i = 0; i < 8; i++) {
      const sep = i === 2 || i === 5;
      const span = el(doc, 'span', sep ? 'sep' : 'dg', sep ? ':' : '0');
      this.face.append(span);
      if (!sep) this.digits.push(span);
    }
    const st = el(doc, 'div', 'clock-status');
    this.mark = el(doc, 'span', 'mark');
    this.mark.setAttribute('aria-hidden', 'true');
    this.text = el(doc, 'span', 'st-text');
    this.right = el(doc, 'span', 'st-right');
    this.resync = el(doc, 'button', 'btn resync', 'いま同期');
    this.resync.type = 'button';
    this.resync.addEventListener('click', () => void this.time.sync());
    st.append(this.mark, this.text, el(doc, 'span', 'st-sp'), this.right, this.resync);
    this.root.append(top, this.face, st);
    parent.append(this.root);
    this.ro = new (win as Window & typeof globalThis).ResizeObserver(() => this.fit());
    this.ro.observe(this.root);
    this.loop();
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
    probe.style.cssText = `position:absolute;visibility:hidden;white-space:pre;font-size:100px;font-feature-settings:"tnum" 1;font-family:${family};font-weight:${weight}`;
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

  /** 数字を枠いっぱいの大きさにする */
  private fit(): void {
    const faceBox = this.face.getBoundingClientRect();
    const rootBox = this.root.getBoundingClientRect();
    const totalEm = this.metrics.digitEm * 6 + this.metrics.sepEm * 2;
    const availW = rootBox.width * (this.opt.compact ? 0.92 : 0.9);
    const availH = faceBox.height;
    if (availW <= 0 || availH <= 0) return;
    const size = Math.min(availW / totalEm, availH / 1.05);
    this.face.style.fontSize = `${Math.max(8, Math.floor(size))}px`;
  }

  private loop = (): void => {
    if (this.stopped) return;
    this.render();
    this.raf = this.win.requestAnimationFrame(this.loop);
  };

  private render(): void {
    const now = this.time.now();
    const p = toJst(now);
    const t = hms(p);
    if (t !== this.lastText) {
      const s = `${pad2(p.h)}${pad2(p.mi)}${pad2(p.s)}`;
      for (let i = 0; i < 6; i++) if (this.digits[i]!.textContent !== s[i]) this.digits[i]!.textContent = s[i]!;
      this.face.setAttribute('aria-label', `日本時間 ${p.h}時${p.mi}分${p.s}秒`);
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
        text = '時刻サーバーに問い合わせ中';
        break;
      case 'unsynced':
        kind = 'stop';
        text = c ? '未同期（端末の時計）' : '未同期：この端末の時計をそのまま表示しています';
        break;
      case 'synced': {
        kind = 'ok';
        text = c ? `同期済み ${errorLabel(st.errorMs)}` : `時刻サーバーと同期済み　誤差 ${errorLabel(st.errorMs)}`;
        const at = this.time.lastSyncAt();
        if (at !== null) right = `${hms(toJst(at))} に同期`;
        break;
      }
      case 'stale':
        kind = 'warn';
        if (st.reason === 'old')
          text = c
            ? `同期が${sinceLabel(st.sinceMs)}止まっています`
            : `同期が${sinceLabel(st.sinceMs)}止まっています。最大 ${errorLabel(st.errorMs)} ずれている可能性`;
        else text = c ? `誤差 ${errorLabel(st.errorMs)}（回線が遅い）` : `回線が遅く、誤差が ${errorLabel(st.errorMs)} あります`;
        break;
    }
    if (this.time.syncing && st.kind !== 'first') right = '同期中…';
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
