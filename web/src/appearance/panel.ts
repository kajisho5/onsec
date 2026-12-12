// 見た目の設定画面
import { EFFECTS, type EffectGroup } from '../effects/catalog';
import {
  type Appearance,
  type BundledFont,
  DEFAULT,
  type EffectSettings,
  PARTICLE_COUNTS,
  TRANSITIONS,
  TRANSITION_LABEL,
  type Transition,
  effectColor,
  effectPeakRgb,
  MIN_CONTRAST,
  PRESETS,
  contrastRatio,
  fontFamily,
  fontLabel,
  hexToRgb,
  isHex,
  luminance,
} from './appearance';
import { averageColor, imageUrl } from './apply';
import { SLOT_COUNT, loadSlot, newId, putFile, saveSlot } from './store';

type LocalFontData = { family: string };
type WindowWithLocalFonts = Window & { queryLocalFonts?: () => Promise<LocalFontData[]> };

const BUNDLED: BundledFont[] = ['Inter', 'JetBrains Mono', 'Noto Sans JP', 'DSEG7'];
const FONT_EXT = /\.(ttf|otf|woff2?)$/i;
const MAX_FILE = 20 * 1024 * 1024;

function h<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  props: Partial<HTMLElementTagNameMap[K]> & { class?: string } = {},
  ...children: (Node | string)[]
): HTMLElementTagNameMap[K] {
  const e = document.createElement(tag);
  const { class: cls, ...rest } = props;
  if (cls) e.className = cls;
  Object.assign(e, rest);
  e.append(...children);
  return e;
}

export class AppearancePanel {
  readonly root: HTMLElement;
  private body: HTMLElement;
  private localFonts: string[] = [];
  private message = '';

  constructor(
    private value: Appearance,
    private readonly onChange: (a: Appearance) => void,
    private readonly onClose: () => void,
    private readonly caps: { webgl2: boolean; floatEffects: boolean },
  ) {
    this.root = h('aside', { class: 'panel', hidden: true });
    this.root.setAttribute('aria-label', '見た目の設定');
    const head = h('div', { class: 'panel-head' }, h('h2', {}, '見た目の設定'));
    const close = h('button', { class: 'link', type: 'button' }, '閉じる');
    close.addEventListener('click', () => this.onClose());
    head.append(close);
    this.body = h('div', { class: 'panel-body' });
    this.root.append(head, this.body);
  }

  set(a: Appearance): void {
    this.value = a;
    if (!this.root.hidden) void this.render();
  }

  open(): void {
    this.root.hidden = false;
    void this.render();
  }
  close(): void {
    this.root.hidden = true;
  }

  private change(patch: Partial<Appearance>): void {
    this.value = { ...this.value, ...patch };
    this.message = '';
    this.onChange(this.value);
    void this.render();
  }

  private async render(): Promise<void> {
    const a = this.value;
    const b = this.body;
    const scroll = b.scrollTop;
    b.replaceChildren();

    // プリセットと保存枠
    const tiles = h('div', { class: 'tiles' });
    // プリセットは色と書体だけを切り替え、エフェクトと切り替わり方は今のままにする
    for (const p of PRESETS)
      tiles.append(this.tile(p.label, p.value, () => this.change({ ...p.value, effect: this.value.effect, transition: this.value.transition })));
    for (let i = 0; i < SLOT_COUNT; i++) {
      const saved = loadSlot(i);
      if (saved) {
        const t = this.tile(`保存${i + 1}`, saved, () => this.change(saved));
        const over = h('button', { class: 'link small', type: 'button' }, '上書き');
        over.addEventListener('click', () => {
          saveSlot(i, this.value);
          this.message = `保存${i + 1}に上書きしました`;
          void this.render();
        });
        t.append(over);
        tiles.append(t);
      } else {
        const btn = h('button', { class: 'tile-btn empty', type: 'button' }, '＋ここに保存');
        btn.addEventListener('click', () => {
          saveSlot(i, this.value);
          this.message = `保存${i + 1}に保存しました`;
          void this.render();
        });
        tiles.append(h('div', { class: 'tile' }, btn, h('span', { class: 'tile-label' }, `保存${i + 1}`)));
      }
    }
    b.append(tiles);
    if (this.message) b.append(h('p', { class: 'note', role: 'status' }, this.message));

    b.append(this.colorRow('数字の色', 'digit'));
    const c = await this.contrast();
    if (c !== null && c.ratio < MIN_CONTRAST)
      b.append(
        h(
          'p',
          { class: 'warn-line', role: 'status' },
          h('span', { class: 'tri' }),
          `${c.byEffect ? '背景エフェクトの明るい所' : '背景'}との差が小さく、離れると読みにくい（${c.ratio.toFixed(1)} : 1。${MIN_CONTRAST} : 1 以上がめやす）`,
        ),
      );
    b.append(this.colorRow('区切り（:）の色', 'separator'));
    b.append(this.colorRow('補足の文字の色', 'sub'));
    b.append(this.backgroundRow());
    if (a.background.kind === 'image') b.append(this.dimRow(a.background.dim));
    b.append(...this.effectRows());
    b.append(this.fontRow());
    b.append(this.fontButtons());
    b.append(this.weightRow());
    b.append(this.transitionRow());
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches)
      b.append(h('p', { class: 'note indent' }, '端末の設定で動きを減らしているため、数字は瞬時に切り替えています'));
    b.append(this.colorRow('注意の色', 'warn'));
    b.append(this.colorRow('未同期の色', 'stop'));
    const reset = h('button', { class: 'link', type: 'button' }, '初期値に戻す');
    reset.addEventListener('click', () => this.change(DEFAULT));
    b.append(h('div', { class: 'row-end' }, reset));
    b.scrollTop = scroll;
  }

  private tile(label: string, a: Appearance, onClick: () => void): HTMLElement {
    const btn = h('button', { class: 'tile-btn', type: 'button' }, '12:00');
    btn.style.background = a.background.kind === 'color' ? a.background.color : a.bgColor;
    btn.style.color = a.digit;
    btn.style.fontFamily = fontFamily(a.font);
    btn.style.fontWeight = String(a.weight);
    btn.setAttribute('aria-label', `${label}の見た目にする`);
    btn.addEventListener('click', onClick);
    return h('div', { class: 'tile' }, btn, h('span', { class: 'tile-label' }, label));
  }

  private colorRow(label: string, key: 'digit' | 'separator' | 'sub' | 'warn' | 'stop'): HTMLElement {
    const id = `c-${key}`;
    const picker = h('input', { type: 'color', value: this.value[key].toLowerCase(), id, class: 'swatch' });
    const text = h('input', { type: 'text', value: this.value[key].toUpperCase(), class: 'hex', maxLength: 7, spellcheck: false });
    text.setAttribute('aria-label', `${label}（16進）`);
    picker.addEventListener('input', () => this.change({ [key]: picker.value.toUpperCase() }));
    text.addEventListener('change', () => {
      const v = text.value.trim().startsWith('#') ? text.value.trim() : `#${text.value.trim()}`;
      if (isHex(v)) this.change({ [key]: v.toUpperCase() });
      else {
        text.value = this.value[key];
        this.message = '色は #RRGGBB の形（例：#E8E6E1）で入れてください';
        void this.render();
      }
    });
    return h('div', { class: 'row' }, h('label', { class: 'k', htmlFor: id }, label), picker, text);
  }

  private backgroundRow(): HTMLElement {
    const a = this.value;
    const isImg = a.background.kind === 'image';
    const seg = h('div', { class: 'seg', role: 'group' });
    seg.setAttribute('aria-label', '背景の種類');
    const colorBtn = h('button', { type: 'button', class: isImg ? '' : 'on' }, '色');
    const imgBtn = h('button', { type: 'button', class: isImg ? 'on' : '' }, '画像');
    colorBtn.setAttribute('aria-pressed', String(!isImg));
    imgBtn.setAttribute('aria-pressed', String(isImg));
    seg.append(colorBtn, imgBtn);
    colorBtn.addEventListener('click', () => this.change({ background: { kind: 'color', color: a.bgColor } }));
    const file = h('input', { type: 'file', accept: 'image/*', hidden: true });
    imgBtn.addEventListener('click', () => file.click());
    file.addEventListener('change', async () => {
      const f = file.files?.[0];
      if (!f) return;
      if (f.size > MAX_FILE) {
        this.message = '画像が大きすぎます（20MBまで）';
        return void this.render();
      }
      const id = newId('img');
      await putFile(id, f);
      this.change({ background: { kind: 'image', imageId: id, dim: 0.35 } });
    });
    const row = h('div', { class: 'row' }, h('span', { class: 'k' }, '背景'), seg, file);
    if (!isImg) {
      const picker = h('input', { type: 'color', value: a.bgColor.toLowerCase(), class: 'swatch' });
      picker.setAttribute('aria-label', '背景の色');
      picker.addEventListener('input', () => {
        const c = picker.value.toUpperCase();
        this.change({ bgColor: c, background: { kind: 'color', color: c } });
      });
      const text = h('input', { type: 'text', value: a.bgColor, class: 'hex', maxLength: 7, spellcheck: false });
      text.setAttribute('aria-label', '背景の色（16進）');
      text.addEventListener('change', () => {
        const v = text.value.trim().startsWith('#') ? text.value.trim() : `#${text.value.trim()}`;
        if (isHex(v)) this.change({ bgColor: v.toUpperCase(), background: { kind: 'color', color: v.toUpperCase() } });
        else text.value = a.bgColor;
      });
      row.append(picker, text);
    } else {
      const again = h('button', { type: 'button', class: 'btn small' }, '別の画像');
      again.addEventListener('click', () => file.click());
      row.append(again);
    }
    return row;
  }

  private dimRow(dim: number): HTMLElement {
    const r = h('input', { type: 'range', min: '0', max: '80', step: '5', value: String(Math.round(dim * 100)), id: 'dim' });
    const out = h('span', { class: 'val' }, `${Math.round(dim * 100)}%`);
    r.addEventListener('input', () => {
      out.textContent = `${r.value}%`;
    });
    r.addEventListener('change', () => {
      const bg = this.value.background;
      if (bg.kind === 'image') this.change({ background: { ...bg, dim: Number(r.value) / 100 } });
    });
    return h('div', { class: 'row' }, h('label', { class: 'k', htmlFor: 'dim' }, '画像の暗さ'), r, out);
  }

  private fontRow(): HTMLElement {
    const a = this.value;
    const sel = h('select', { id: 'font', class: 'sel' });
    const opt = (value: string, label: string) => h('option', { value, textContent: label });
    for (const n of BUNDLED) sel.append(opt(`b:${n}`, fontLabel({ kind: 'bundled', name: n })));
    const locals = new Set(this.localFonts);
    if (a.font.kind === 'local') locals.add(a.font.family);
    if (locals.size) {
      const g = h('optgroup', { label: 'この端末の書体' });
      for (const f of [...locals].sort((x, y) => x.localeCompare(y, 'ja'))) g.append(opt(`l:${f}`, f));
      sel.append(g);
    }
    if (a.font.kind === 'file') sel.append(opt('f:current', fontLabel(a.font)));
    sel.value = a.font.kind === 'bundled' ? `b:${a.font.name}` : a.font.kind === 'local' ? `l:${a.font.family}` : 'f:current';
    sel.addEventListener('change', () => {
      const v = sel.value;
      if (v.startsWith('b:')) this.change({ font: { kind: 'bundled', name: v.slice(2) as BundledFont } });
      else if (v.startsWith('l:')) this.change({ font: { kind: 'local', family: v.slice(2) } });
    });
    return h('div', { class: 'row' }, h('label', { class: 'k', htmlFor: 'font' }, '書体'), sel);
  }

  private fontButtons(): HTMLElement {
    const wrap = h('div', { class: 'row sub-row' });
    const w = window as WindowWithLocalFonts;
    if (typeof w.queryLocalFonts === 'function') {
      const btn = h('button', { type: 'button', class: 'btn small' }, 'この端末の書体を一覧に出す');
      btn.addEventListener('click', async () => {
        try {
          const list = await w.queryLocalFonts!();
          this.localFonts = [...new Set(list.map((f) => f.family))];
          this.message = `${this.localFonts.length}個の書体を一覧に足しました`;
        } catch (e) {
          this.message = '書体の一覧を読めませんでした（ブラウザで許可されていない可能性があります）';
          console.warn(e);
        }
        void this.render();
      });
      wrap.append(btn);
    }
    const file = h('input', { type: 'file', accept: '.ttf,.otf,.woff,.woff2', hidden: true });
    const btn = h('button', { type: 'button', class: 'btn small' }, '書体ファイルを読み込む');
    btn.addEventListener('click', () => file.click());
    file.addEventListener('change', async () => {
      const f = file.files?.[0];
      if (!f) return;
      if (!FONT_EXT.test(f.name) || f.size > MAX_FILE) {
        this.message = '書体ファイルは .ttf .otf .woff .woff2（20MBまで）を選んでください';
        return void this.render();
      }
      try {
        const face = new FontFace('onsec-check', await f.arrayBuffer());
        await face.load();
      } catch {
        this.message = 'この書体ファイルは読めませんでした';
        return void this.render();
      }
      const id = newId('font');
      await putFile(id, f);
      this.change({ font: { kind: 'file', fileId: id, family: `onsec-${id}`, label: f.name.replace(FONT_EXT, '') } });
    });
    wrap.append(btn, file);
    return wrap;
  }

  private setEffect(patch: Partial<EffectSettings>): void {
    this.change({ effect: { ...this.value.effect, ...patch } });
  }

  private effectRows(): HTMLElement[] {
    const e = this.value.effect;
    const rows: HTMLElement[] = [];
    const sel = h('select', { id: 'fx', class: 'sel', disabled: !this.caps.webgl2 });
    sel.append(h('option', { value: 'none', textContent: 'なし' }));
    const groups = new Map<EffectGroup, HTMLOptGroupElement>();
    for (const d of EFFECTS) {
      let g = groups.get(d.group);
      if (!g) {
        g = h('optgroup', { label: d.group });
        groups.set(d.group, g);
        sel.append(g);
      }
      g.append(h('option', { value: d.id, textContent: d.name }));
    }
    sel.value = e.id;
    sel.addEventListener('change', () => this.setEffect({ id: sel.value as EffectSettings['id'] }));
    rows.push(h('div', { class: 'row' }, h('label', { class: 'k', htmlFor: 'fx' }, '背景エフェクト'), sel));
    if (!this.caps.webgl2) {
      rows.push(h('p', { class: 'note indent' }, 'この端末のブラウザは WebGL2 に対応していないため、背景エフェクトを使えません'));
      return rows;
    }
    if (e.id === 'none') return rows;
    const def = EFFECTS.find((d) => d.id === e.id)!;
    rows.push(this.rangeRow('fx-strength', '強さ', 0, 100, 5, Math.round(e.strength * 100), '%', (v) => this.setEffect({ strength: v / 100 })));
    rows.push(this.rangeRow('fx-speed', '速さ', 25, 200, 25, Math.round(e.speed * 100), '%', (v) => this.setEffect({ speed: v / 100 })));
    // 色：数字と同じ／指定
    const same = e.color === null;
    const seg = h('div', { class: 'seg', role: 'group' });
    seg.setAttribute('aria-label', 'エフェクトの色');
    const sameBtn = h('button', { type: 'button', class: same ? 'on' : '' }, '数字と同じ');
    const pickBtn = h('button', { type: 'button', class: same ? '' : 'on' }, '指定');
    sameBtn.setAttribute('aria-pressed', String(same));
    pickBtn.setAttribute('aria-pressed', String(!same));
    sameBtn.addEventListener('click', () => this.setEffect({ color: null }));
    pickBtn.addEventListener('click', () => this.setEffect({ color: effectColor(this.value) }));
    seg.append(sameBtn, pickBtn);
    const colorRow = h('div', { class: 'row' }, h('span', { class: 'k' }, 'エフェクトの色'), seg);
    if (!same) {
      const picker = h('input', { type: 'color', value: e.color!.toLowerCase(), class: 'swatch' });
      picker.setAttribute('aria-label', 'エフェクトの色を選ぶ');
      picker.addEventListener('input', () => this.setEffect({ color: picker.value.toUpperCase() }));
      colorRow.append(picker);
    }
    rows.push(colorRow);
    if (def.kind === 'points') {
      const ps = h('div', { class: 'seg', role: 'group' });
      ps.setAttribute('aria-label', '粒子の数');
      for (const n of PARTICLE_COUNTS) {
        const bt = h('button', { type: 'button', class: e.particles === n ? 'on' : '' }, n >= 10000 ? `${n / 10000}万` : `${n / 1000}千`);
        bt.setAttribute('aria-pressed', String(e.particles === n));
        bt.addEventListener('click', () => this.setEffect({ particles: n }));
        ps.append(bt);
      }
      rows.push(h('div', { class: 'row' }, h('span', { class: 'k' }, '粒子の数'), ps));
    }
    if (def.usesSecond) rows.push(this.checkRow('fx-sec', '正しい秒に合わせて動かす', e.syncToSecond, (v) => this.setEffect({ syncToSecond: v })));
    rows.push(this.checkRow('fx-low', '省電力（1秒に30コマまで）', e.lowPower, (v) => this.setEffect({ lowPower: v })));
    if (this.caps.floatEffects)
      rows.push(this.checkRow('fx-float', 'フロート表示の小窓にも出す', e.inFloat, (v) => this.setEffect({ inFloat: v })));
    return rows;
  }

  private rangeRow(id: string, label: string, min: number, max: number, step: number, value: number, unit: string, commit: (v: number) => void): HTMLElement {
    const r = h('input', { type: 'range', min: String(min), max: String(max), step: String(step), value: String(value), id });
    const out = h('span', { class: 'val' }, `${value}${unit}`);
    r.addEventListener('input', () => {
      out.textContent = `${r.value}${unit}`;
    });
    r.addEventListener('change', () => commit(Number(r.value)));
    return h('div', { class: 'row' }, h('label', { class: 'k', htmlFor: id }, label), r, out);
  }

  private checkRow(id: string, label: string, value: boolean, commit: (v: boolean) => void): HTMLElement {
    const c = h('input', { type: 'checkbox', id, checked: value, class: 'check' });
    c.addEventListener('change', () => commit(c.checked));
    return h('div', { class: 'row sub-row check-row' }, c, h('label', { htmlFor: id }, label));
  }

  private transitionRow(): HTMLElement {
    const sel = h('select', { id: 'tr', class: 'sel' });
    for (const t of TRANSITIONS) sel.append(h('option', { value: t, textContent: TRANSITION_LABEL[t] }));
    sel.value = this.value.transition;
    sel.addEventListener('change', () => this.change({ transition: sel.value as Transition }));
    return h('div', { class: 'row' }, h('label', { class: 'k', htmlFor: 'tr' }, '数字の切り替わり'), sel);
  }

  private weightRow(): HTMLElement {
    const r = h('input', { type: 'range', min: '100', max: '900', step: '100', value: String(this.value.weight), id: 'weight' });
    const out = h('span', { class: 'val' }, String(this.value.weight));
    r.addEventListener('input', () => {
      out.textContent = r.value;
    });
    r.addEventListener('change', () => this.change({ weight: Number(r.value) }));
    return h('div', { class: 'row' }, h('label', { class: 'k', htmlFor: 'weight' }, '太さ'), r, out);
  }

  /**
   * 数字の色と背景の見分けやすさ。背景が画像なら平均の明るさで計算する。
   * エフェクトがあるときは、エフェクトがいちばん明るく光った所とも比べ、低いほうを返す。
   */
  private async contrast(): Promise<{ ratio: number; byEffect: boolean } | null> {
    const a = this.value;
    const fg = luminance(hexToRgb(a.digit));
    let bg: [number, number, number];
    if (a.background.kind === 'color') bg = hexToRgb(a.background.color);
    else {
      const url = await imageUrl(a.background.imageId);
      if (!url) return null;
      try {
        const avg = await averageColor(url);
        const dim = a.background.dim;
        bg = avg.map((c) => c * (1 - dim)) as [number, number, number];
      } catch (e) {
        console.warn(e);
        return null;
      }
    }
    const base = contrastRatio(fg, luminance(bg));
    if (a.effect.id === 'none' || !this.caps.webgl2) return { ratio: base, byEffect: false };
    const peak = contrastRatio(fg, luminance(effectPeakRgb(bg, hexToRgb(effectColor(a)), a.effect.strength)));
    return peak < base ? { ratio: peak, byEffect: true } : { ratio: base, byEffect: false };
  }
}
