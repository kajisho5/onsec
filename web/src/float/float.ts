// フロート表示（他のソフトの上に常に出る小窓）
// 1) Document Picture-in-Picture（Chrome・Edge・Firefox）：本物の HTML をそのまま小窓に出す
// 2) 使えないブラウザ（Safari など）：時計を canvas に描いて動画にし、動画の小窓機能で出す
import type { Appearance } from '../appearance/appearance';
import { fontFamily } from '../appearance/appearance';
import { applyAppearance, imageUrl } from '../appearance/apply';
import { ClockView } from '../clock/clockView';
import { hourParts, pad2, toZoned } from '../clock/format';
import { currentZone } from '../timeZone';
import { EffectHost } from '../effects/host';
import { type AnalogLayers, analogLayers } from '../clock/analogLayers';
import { ANALOG_FRAME, type AnalogImages, drawAnalogDial, loadAnalogImages } from './analogFrame';
import type { TimeService } from '../time';

type DocPip = { requestWindow(o?: { width?: number; height?: number }): Promise<Window>; window: Window | null };
const docPip = (): DocPip | undefined => (window as Window & { documentPictureInPicture?: DocPip }).documentPictureInPicture;

const canVideoPip = (): boolean =>
  document.pictureInPictureEnabled === true &&
  typeof HTMLCanvasElement !== 'undefined' &&
  typeof HTMLCanvasElement.prototype.captureStream === 'function';

export const floatSupported = (): boolean => docPip() !== undefined || canVideoPip();

export class FloatController {
  private pipWin: Window | null = null;
  private view: ClockView | null = null;
  private fx: EffectHost | null = null;
  private video: VideoPip | null = null;

  constructor(
    private readonly time: TimeService,
    private appearance: Appearance,
  ) {}

  get isOpen(): boolean {
    return this.pipWin !== null || this.video !== null;
  }

  async toggle(): Promise<void> {
    if (this.isOpen) return this.close();
    const dp = docPip();
    if (dp) return this.openDocPip(dp);
    if (canVideoPip()) {
      this.video = new VideoPip(this.time, this.appearance, () => (this.video = null));
      await this.video.open();
    }
  }

  close(): void {
    this.pipWin?.close();
    this.video?.close();
  }

  async setAppearance(a: Appearance): Promise<void> {
    this.appearance = a;
    if (this.pipWin && this.view) {
      await applyAppearance(this.pipWin, a);
      this.view.setTransition(a.transition);
      this.view.setLook(a);
      this.fx?.set(a, a.effect.inFloat);
      await this.view.remeasure(fontFamily(a.font), a.weight);
    }
    this.video?.setAppearance(a);
  }

  renderStatus(): void {
    this.view?.renderStatus();
  }

  private async openDocPip(dp: DocPip): Promise<void> {
    // アナログは縦長の窓（文字盤＋同期の状態の1行）、デジタルは横長の窓
    const win = await dp.requestWindow(this.appearance.display === 'analog' ? { width: 300, height: 350 } : { width: 360, height: 140 });
    // 画面の決まり（CSS・同梱書体）を小窓にも写す
    for (const node of document.querySelectorAll('link[rel="stylesheet"], style')) win.document.head.append(node.cloneNode(true));
    win.document.title = 'onsec';
    win.document.documentElement.lang = 'ja';
    win.document.body.className = 'pip';
    this.pipWin = win;
    this.view = new ClockView(win, win.document.body, this.time, { compact: true });
    this.view.setTransition(this.appearance.transition);
    this.view.setLook(this.appearance);
    // 小窓のエフェクトは初期値オフ（設定の「フロート表示にも出す」でオン）
    this.fx = new EffectHost(win, win.document.body, this.time, (t) => console.warn(t));
    this.fx.set(this.appearance, this.appearance.effect.inFloat);
    await applyAppearance(win, this.appearance);
    await this.view.remeasure(fontFamily(this.appearance.font), this.appearance.weight);
    win.addEventListener('pagehide', () => {
      this.view?.destroy();
      this.view = null;
      this.fx?.destroy();
      this.fx = null;
      this.pipWin = null;
    });
  }
}

/** 動画の小窓機能を使う方式。canvas に描いた時計を動画として流す */
class VideoPip {
  private canvas = document.createElement('canvas');
  private videoEl = document.createElement('video');
  private timer: ReturnType<typeof setTimeout> | undefined;
  private raf = 0;
  private closed = false;

  constructor(
    private readonly time: TimeService,
    private a: Appearance,
    private readonly onClosed: () => void,
  ) {
    this.canvas.width = 720;
    this.canvas.height = 220;
    this.videoEl.muted = true;
    this.videoEl.playsInline = true;
  }

  private bgImage: HTMLImageElement | null = null;
  setAppearance(a: Appearance): void {
    this.a = a;
    void this.loadBg();
    this.loadAnalog().catch((e) => console.warn('小窓のアナログ時計を用意できませんでした:', e));
  }

  /** アナログのときの部品の画像。見た目が変わったら作り直す */
  private analog: { layers: AnalogLayers; images: AnalogImages } | null = null;
  private async loadAnalog(): Promise<void> {
    if (this.a.display !== 'analog') return void (this.analog = null);
    const layers = await analogLayers(document, this.a);
    if (this.analog?.layers.key === layers.key) return;
    this.analog = { layers, images: await loadAnalogImages(layers) };
    this.lastKey = '';
  }
  private async loadBg(): Promise<void> {
    const bg = this.a.background;
    if (bg.kind !== 'image') return void (this.bgImage = null);
    const url = await imageUrl(bg.imageId);
    if (!url) return void (this.bgImage = null);
    const img = new Image();
    img.src = url;
    await img.decode();
    this.bgImage = img;
    this.lastKey = '';
  }

  async open(): Promise<void> {
    await document.fonts.load(`${this.a.weight} 100px ${fontFamily(this.a.font)}`, '0123456789:');
    await this.loadBg();
    await this.loadAnalog();
    this.draw();
    this.videoEl.srcObject = this.canvas.captureStream(30);
    await this.videoEl.play();
    this.videoEl.addEventListener('leavepictureinpicture', () => this.close());
    this.loop();
    await this.videoEl.requestPictureInPicture();
  }

  close(): void {
    if (this.closed) return;
    this.closed = true;
    clearTimeout(this.timer);
    cancelAnimationFrame(this.raf);
    if (document.pictureInPictureElement === this.videoEl) void document.exitPictureInPicture();
    (this.videoEl.srcObject as MediaStream | null)?.getTracks().forEach((t) => t.stop());
    this.onClosed();
  }

  /** 表に出ている間は毎フレーム、裏に回ったら次の秒の切り替わりに合わせて描く */
  private loop = (): void => {
    if (this.closed) return;
    this.draw();
    if (document.visibilityState === 'visible') {
      this.raf = requestAnimationFrame(this.loop);
    } else {
      const ms = 1000 - (this.time.now() % 1000);
      this.timer = setTimeout(this.loop, ms + 2);
    }
  };

  private lastKey = '';
  private draw(): void {
    const now = this.time.now();
    const st = this.time.status();
    const p = toZoned(now, currentZone());
    const { hour, period } = hourParts(p.h, this.a.hourFormat);
    // 小窓には同期の状態の文を出さない。秒を信じられないとき（未同期）は秒を「--」にする
    const trust = st.kind !== 'unsynced';
    const t = `${hour}:${pad2(p.mi)}:${trust ? pad2(p.s) : '--'}`;
    const analog = this.a.display === 'analog' ? this.analog : null;
    const key = `${period}${t}|${st.kind}|${JSON.stringify(this.a)}|${analog?.layers.key ?? ''}`;
    if (key === this.lastKey) return;
    this.lastKey = key;
    const frame = analog ? ANALOG_FRAME : { width: 720, height: 220 };
    if (this.canvas.width !== frame.width || this.canvas.height !== frame.height) {
      this.canvas.width = frame.width;
      this.canvas.height = frame.height;
    }
    const c = this.canvas.getContext('2d');
    if (!c) return;
    const W = this.canvas.width;
    const H = this.canvas.height;
    c.fillStyle = this.a.background.kind === 'color' ? this.a.background.color : this.a.bgColor;
    c.fillRect(0, 0, W, H);
    if (this.bgImage && this.a.background.kind === 'image') {
      const img = this.bgImage;
      const r = Math.max(W / img.naturalWidth, H / img.naturalHeight);
      const iw = img.naturalWidth * r;
      const ih = img.naturalHeight * r;
      c.drawImage(img, (W - iw) / 2, (H - ih) / 2, iw, ih);
      c.fillStyle = `rgba(0,0,0,${this.a.background.dim})`;
      c.fillRect(0, 0, W, H);
    }
    if (analog) {
      drawAnalogDial(c, W, analog.layers, analog.images, p, this.a.hourFormat, trust, this.a);
      return;
    }
    // 数字（幅をそろえて描く）
    const fam = fontFamily(this.a.font);
    c.font = `${this.a.weight} 100px ${fam}`;
    let dw = 0;
    for (const ch of '0123456789') dw = Math.max(dw, c.measureText(ch).width);
    const sw = Math.max(c.measureText(':').width, 20);
    // AM/PM・午前/午後は数字の 0.3 倍の大きさで、時の左に置く
    const pFont = (sz: number) => `600 ${sz}px "Inter Variable", "Noto Sans JP Variable", sans-serif`;
    c.font = pFont(30);
    const pw = period ? c.measureText(period).width + 8 : 0;
    const digitsW = (t.length - 2) * dw + sw * 2;
    const total = digitsW + pw;
    const size = Math.min(((W * 0.92) / total) * 100, H * 0.8);
    const k = size / 100;
    c.textBaseline = 'alphabetic';
    let x = (W - total * k) / 2;
    // 数字の高さ（約 0.72 倍）の真ん中を小窓の真ん中に合わせる
    const y = H / 2 + size * 0.36;
    if (period) {
      c.font = pFont(size * 0.3);
      c.fillStyle = this.a.sub;
      c.textAlign = 'left';
      c.fillText(period, x, y - size * 0.42);
      x += pw * k;
    }
    c.font = `${this.a.weight} ${size}px ${fam}`;
    c.textAlign = 'center';
    for (const ch of t) {
      const w = ch === ':' ? sw * k : dw * k;
      c.fillStyle = ch === ':' ? this.a.separator : this.a.digit;
      c.fillText(ch, x + w / 2, y);
      x += w;
    }
  }
}
