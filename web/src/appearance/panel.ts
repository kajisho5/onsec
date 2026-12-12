// 見た目の設定画面
import { pageUrl } from '../env';
import { EFFECTS, effectGroupLabel, type EffectGroup } from '../effects/catalog';
import {
  type Appearance,
  DEFAULT,
  type HourFormat,
  type EffectSettings,
  PARTICLE_COUNTS,
  TRANSITIONS,
  TRANSITION_LABEL,
  type Transition,
  effectColor,
  effectPeakRgb,
  MIN_CONTRAST,
  TEMPLATES,
  contrastRatio,
  fontFamily,
  fontLabel,
  hexToRgb,
  isHex,
  luminance,
} from './appearance';
import { AnalogClock } from '../clock/analog';
import { ANALOG_FACES, photoUrl } from '../clock/analogFaces';
import { averageColor, imageUrl } from './apply';
import { FONTS, FONT_CATS, fontCatLabel, type FontCat } from './fontCatalog';
import { L, LANG } from '../i18n';
import { currentChoice, deviceZone, setChoice, zoneLabel, zoneList } from '../timeZone';
import { ensureBundledFont } from './fontLoader';
import { SLOT_COUNT, loadSlot, newId, putFile, saveSlot } from './store';

type LocalFontData = { family: string };
type WindowWithLocalFonts = Window & { queryLocalFonts?: () => Promise<LocalFontData[]> };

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
  /** 書体の一覧を開いているか、そのときの絞り込み */
  private view: 'main' | 'fonts' = 'main';
  private fontCat: FontCat | 'all' = 'all';
  private fontObserver: IntersectionObserver | null = null;

  constructor(
    private value: Appearance,
    private readonly onChange: (a: Appearance) => void,
    private readonly onClose: () => void,
    private readonly caps: { webgl2: boolean; floatEffects: boolean },
  ) {
    this.root = h('aside', { class: 'panel', hidden: true });
    this.root.setAttribute('aria-label', L('見た目の設定', 'Appearance'));
    const head = h('div', { class: 'panel-head' }, h('h2', {}, L('見た目の設定', 'Appearance')));
    const close = h('button', { class: 'link', type: 'button' }, L('閉じる', 'Close'));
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
    this.view = 'main';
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

  /** 今の見た目が、テンプレート・初期値・保存枠のどれかと同じか（＝切り替えても失われないか） */
  private isKept(): boolean {
    const a = this.value;
    if (sameLook(a, DEFAULT) || TEMPLATES.some((t) => sameLook(a, t.value))) return true;
    return Array.from({ length: SLOT_COUNT }, (_, i) => loadSlot(i)).some((s) => s !== null && sameLook(a, s));
  }

  /**
   * テンプレート・保存枠・初期値に切り替える。今の見た目がどこにも保存されていなければ、
   * 切り替える前に「保存するか」を聞く（自分で作った見た目を、押しまちがいで失わないため）
   */
  private switchTo(next: Appearance): void {
    if (this.isKept()) return this.change(next);
    this.askSave(next);
  }

  private askSave(next: Appearance): void {
    const dlg = h('dialog', { class: 'confirm' });
    dlg.setAttribute('aria-labelledby', 'confirm-title');
    const done = () => {
      dlg.close();
      dlg.remove();
    };
    const slots = h('div', { class: 'tiles' });
    for (let i = 0; i < SLOT_COUNT; i++) {
      const saved = loadSlot(i);
      const label = L(`保存${i + 1}`, `Slot ${i + 1}`);
      const btn = saved
        ? this.tile(L(`${label}に上書き`, `Overwrite ${label}`), saved, () => {}).firstElementChild as HTMLButtonElement
        : h('button', { class: 'tile-btn empty', type: 'button' }, L('空き', 'Empty'));
      btn.setAttribute('aria-label', saved ? L(`${label}に上書きして切り替える`, `Overwrite ${label} and switch`) : L(`${label}に保存して切り替える`, `Save to ${label} and switch`));
      btn.addEventListener('click', () => {
        saveSlot(i, this.value);
        done();
        this.change(next);
        this.message = saved ? L(`前の見た目を${label}に上書きしました`, `Overwrote ${label} with the previous look`) : L(`前の見た目を${label}に保存しました`, `Saved the previous look to ${label}`);
        void this.render();
      });
      slots.append(h('div', { class: 'tile' }, btn, h('span', { class: 'tile-label' }, saved ? L(`${label}に上書き`, `Overwrite ${label}`) : L(`${label}に保存`, `Save to ${label}`))));
    }
    const skip = h('button', { class: 'btn', type: 'button' }, L('保存しないで切り替える', 'Switch without saving'));
    skip.addEventListener('click', () => {
      done();
      this.change(next);
    });
    const cancel = h('button', { class: 'link', type: 'button' }, L('やめる', 'Cancel'));
    cancel.addEventListener('click', done);
    dlg.addEventListener('cancel', (e) => {
      e.preventDefault();
      done();
    });
    dlg.append(
      h('h3', { id: 'confirm-title' }, L('今の見た目は保存されていません', 'The current look is not saved')),
      h('p', { class: 'note' }, L('切り替える前に保存しますか？ 保存先を選んでください', 'Save it before switching? Choose a slot.')),
      slots,
      h('div', { class: 'confirm-actions' }, skip, cancel),
    );
    document.body.append(dlg);
    dlg.showModal();
  }

  private async render(): Promise<void> {
    const a = this.value;
    const b = this.body;
    const scroll = b.scrollTop;
    b.replaceChildren();

    this.fontObserver?.disconnect();
    this.fontObserver = null;
    if (this.view === 'fonts') return this.renderFonts(scroll);

    // テンプレート（4列×5段）
    b.append(h('p', { class: 'sec' }, L('テンプレート', 'Templates')));
    const grid = h('div', { class: 'tpl-grid' });
    for (const t of TEMPLATES) grid.append(this.templateButton(t));
    b.append(grid);

    // 保存枠
    b.append(h('p', { class: 'sec' }, L('自分の設定', 'My looks')));
    const tiles = h('div', { class: 'tiles' });
    for (let i = 0; i < SLOT_COUNT; i++) {
      const saved = loadSlot(i);
      if (saved) {
        const t = this.tile(L(`保存${i + 1}`, `Slot ${i + 1}`), saved, () => this.switchTo(saved));
        const over = h('button', { class: 'link small', type: 'button' }, L('上書き', 'Overwrite'));
        over.addEventListener('click', () => {
          saveSlot(i, this.value);
          this.message = L(`保存${i + 1}に上書きしました`, `Overwrote slot ${i + 1}`);
          void this.render();
        });
        t.append(over);
        tiles.append(t);
      } else {
        const btn = h('button', { class: 'tile-btn empty', type: 'button' }, L('＋ここに保存', '+ Save here'));
        btn.addEventListener('click', () => {
          saveSlot(i, this.value);
          this.message = L(`保存${i + 1}に保存しました`, `Saved to slot ${i + 1}`);
          void this.render();
        });
        tiles.append(h('div', { class: 'tile' }, btn, h('span', { class: 'tile-label' }, L(`保存${i + 1}`, `Slot ${i + 1}`))));
      }
    }
    b.append(tiles);
    if (this.message) b.append(h('p', { class: 'note', role: 'status' }, this.message));

    b.append(...this.displayRows());

    b.append(this.colorRow(L('数字の色', 'Digits'), 'digit'));
    const c = await this.contrast();
    if (c !== null && c.ratio < MIN_CONTRAST)
      b.append(
        h(
          'p',
          { class: 'warn-line', role: 'status' },
          h('span', { class: 'tri' }),
          L(`${c.byEffect ? '背景エフェクトの明るい所' : '背景'}との差が小さく、離れると読みにくい（${c.ratio.toFixed(1)} : 1。${MIN_CONTRAST} : 1 以上がめやす）`, `Low contrast with the ${c.byEffect ? 'bright parts of the effect' : 'background'}; hard to read from a distance (${c.ratio.toFixed(1)} : 1; aim for ${MIN_CONTRAST} : 1 or more)`),
        ),
      );
    b.append(this.colorRow(L('区切り（:）の色', 'Separator (:)'), 'separator'));
    b.append(this.colorRow(L('補足の文字の色', 'Secondary text'), 'sub'));
    b.append(this.backgroundRow());
    if (a.background.kind === 'image') b.append(this.dimRow(a.background.dim));
    b.append(...this.effectRows());
    b.append(this.fontRow());
    b.append(this.weightRow());
    b.append(this.transitionRow());
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches)
      b.append(h('p', { class: 'note indent' }, L('端末の設定で動きを減らしているため、数字は瞬時に切り替えています', 'Reduce Motion is on, so digits change instantly')));
    b.append(this.colorRow(L('注意の色', 'Warning'), 'warn'));
    b.append(this.colorRow(L('未同期の色', 'Not synced'), 'stop'));
    const reset = h('button', { class: 'link', type: 'button' }, L('初期値に戻す', 'Reset to default'));
    reset.addEventListener('click', () => this.switchTo(DEFAULT));
    b.append(h('div', { class: 'row-end' }, reset));
    // Apple の決まり（5.1.1）：プライバシーポリシーはアプリの中から開けること
    const link = (label: string, href: string) => h('a', { class: 'link small', href, target: '_blank', rel: 'noopener' }, label);
    b.append(h('div', { class: 'panel-links' }, link(L('プライバシーポリシー', 'Privacy Policy'), pageUrl('/privacy/', LANG)), link(L('サポート', 'Support'), pageUrl('/support/', LANG))));
    b.scrollTop = scroll;
  }

  private tile(label: string, a: Appearance, onClick: () => void): HTMLElement {
    const btn = h('button', { class: 'tile-btn', type: 'button' }, '12:00');
    btn.style.background = a.background.kind === 'color' ? a.background.color : a.bgColor;
    btn.style.color = a.digit;
    btn.style.fontFamily = fontFamily(a.font);
    btn.style.fontWeight = String(a.weight);
    btn.setAttribute('aria-label', L(`${label}の見た目にする`, `Use ${label}`));
    btn.addEventListener('click', onClick);
    return h('div', { class: 'tile' }, btn, h('span', { class: 'tile-label' }, label));
  }

  private templateButton(t: (typeof TEMPLATES)[number]): HTMLElement {
    const v = t.value;
    const on = sameLook(this.value, v);
    const btn = h('button', { class: on ? 'tpl on' : 'tpl', type: 'button' });
    btn.style.background = v.bgColor;
    const num = h('span', { class: 'tpl-num' }, '29');
    num.style.color = v.digit;
    num.style.fontFamily = fontFamily(v.font);
    num.style.fontWeight = String(v.weight);
    btn.append(num, h('span', { class: 'tpl-label' }, t.label));
    btn.setAttribute('aria-label', L(`テンプレート「${t.label}」にする`, `Use template ${t.label}`));
    btn.setAttribute('aria-pressed', String(on));
    if (v.font.kind === 'bundled') ensureBundledFont(window, v.font.name).catch((e: unknown) => console.warn(e));
    btn.addEventListener('click', () => {
      const cur = this.value.effect;
      const fx = v.effect;
      // 切り替わり方と、粒子の数・省電力などの端末に合わせた設定は今のままにする
      // 切り替わり方・表示の形（デジタル／アナログ）・時刻の表し方も今のまま
      this.switchTo({
        ...v,
        transition: this.value.transition,
        display: this.value.display,
        analogFace: this.value.analogFace,
        secondMotion: this.value.secondMotion,
        hourFormat: this.value.hourFormat,
        effect: fx.id === 'none' ? { ...cur, id: 'none' } : { ...cur, id: fx.id, strength: fx.strength, speed: fx.speed, color: fx.color },
      });
    });
    return btn;
  }

  /** 書体の一覧（種類で絞り込み、数字の見本で選ぶ） */
  private renderFonts(scroll: number): void {
    const b = this.body;
    const a = this.value;
    const back = h('button', { class: 'link back', type: 'button' }, L('← 見た目の設定に戻る', '← Back to Appearance'));
    back.addEventListener('click', () => {
      this.view = 'main';
      void this.render();
    });
    b.append(back);
    const chips = h('div', { class: 'chips', role: 'group' });
    chips.setAttribute('aria-label', L('書体の種類', 'Font categories'));
    for (const c of ['all', ...FONT_CATS] as const) {
      const on = this.fontCat === c;
      const chip = h('button', { type: 'button', class: on ? 'chip on' : 'chip' }, c === 'all' ? L('すべて', 'All') : fontCatLabel(c));
      chip.setAttribute('aria-pressed', String(on));
      chip.addEventListener('click', () => {
        this.fontCat = c;
        this.body.scrollTop = 0;
        void this.render();
      });
      chips.append(chip);
    }
    b.append(chips);
    if (this.message) b.append(h('p', { class: 'note', role: 'status' }, this.message));

    const obs = new IntersectionObserver(
      (list) => {
        for (const e of list) {
          if (!e.isIntersecting) continue;
          obs.unobserve(e.target);
          const id = (e.target as HTMLElement).dataset.font!;
          ensureBundledFont(window, id).catch((err: unknown) => console.warn(err));
        }
      },
      { root: b, rootMargin: '200px 0px' },
    );
    this.fontObserver = obs;
    const list = h('div', { class: 'font-list' });
    let lastCat = '';
    for (const f of FONTS) {
      if (this.fontCat !== 'all' && f.cat !== this.fontCat) continue;
      if (f.cat !== lastCat) {
        list.append(h('p', { class: 'sec' }, fontCatLabel(f.cat)));
        lastCat = f.cat;
      }
      const on = a.font.kind === 'bundled' && a.font.name === f.id;
      const row = h('button', { type: 'button', class: on ? 'font-row on' : 'font-row' });
      row.dataset.font = f.id;
      const smp = h('span', { class: 'font-smp' }, '17:38:29');
      smp.style.fontFamily = fontFamily({ kind: 'bundled', name: f.id });
      row.append(smp, h('span', { class: 'font-name' }, f.id === 'Inter' ? L(`${f.label}（標準）`, `${f.label} (default)`) : f.label));
      if (on) row.append(h('span', { class: 'font-check' }, '✓'));
      row.setAttribute('aria-pressed', String(on));
      row.addEventListener('click', async () => {
        try {
          await ensureBundledFont(window, f.id);
        } catch (e) {
          this.message = e instanceof Error ? e.message : String(e);
          return void this.render();
        }
        this.change({ font: { kind: 'bundled', name: f.id } });
      });
      obs.observe(row);
      list.append(row);
    }
    b.append(list);
    if (this.fontCat === 'all') {
      b.append(h('p', { class: 'sec' }, L('ほかの書体', 'Other fonts')));
      const locals = new Set(this.localFonts);
      if (a.font.kind === 'local') locals.add(a.font.family);
      for (const fam of [...locals].sort((x, y) => x.localeCompare(y, 'ja'))) {
        const on = a.font.kind === 'local' && a.font.family === fam;
        const row = h('button', { type: 'button', class: on ? 'font-row on' : 'font-row' });
        const smp = h('span', { class: 'font-smp' }, '17:38:29');
        smp.style.fontFamily = fontFamily({ kind: 'local', family: fam });
        row.append(smp, h('span', { class: 'font-name' }, L(`${fam}（この端末）`, `${fam} (this device)`)));
        if (on) row.append(h('span', { class: 'font-check' }, '✓'));
        row.addEventListener('click', () => this.change({ font: { kind: 'local', family: fam } }));
        list.append(row);
      }
      if (a.font.kind === 'file') {
        const row = h('div', { class: 'font-row on' }, h('span', { class: 'font-smp' }, '17:38:29'), h('span', { class: 'font-name' }, fontLabel(a.font)), h('span', { class: 'font-check' }, '✓'));
        (row.firstChild as HTMLElement).style.fontFamily = fontFamily(a.font);
        b.append(row);
      }
      b.append(this.fontButtons());
    }
    b.scrollTop = scroll;
  }

  private colorRow(label: string, key: 'digit' | 'separator' | 'sub' | 'warn' | 'stop'): HTMLElement {
    const id = `c-${key}`;
    const picker = h('input', { type: 'color', value: this.value[key].toLowerCase(), id, class: 'swatch' });
    const text = h('input', { type: 'text', value: this.value[key].toUpperCase(), class: 'hex', maxLength: 7, spellcheck: false });
    text.setAttribute('aria-label', L(`${label}（16進）`, `${label} (hex)`));
    picker.addEventListener('input', () => this.change({ [key]: picker.value.toUpperCase() }));
    text.addEventListener('change', () => {
      const v = text.value.trim().startsWith('#') ? text.value.trim() : `#${text.value.trim()}`;
      if (isHex(v)) this.change({ [key]: v.toUpperCase() });
      else {
        text.value = this.value[key];
        this.message = L('色は #RRGGBB の形（例：#E8E6E1）で入れてください', 'Enter a color as #RRGGBB (e.g. #E8E6E1)');
        void this.render();
      }
    });
    return h('div', { class: 'row' }, h('label', { class: 'k', htmlFor: id }, label), picker, text);
  }

  private backgroundRow(): HTMLElement {
    const a = this.value;
    const isImg = a.background.kind === 'image';
    const seg = h('div', { class: 'seg', role: 'group' });
    seg.setAttribute('aria-label', L('背景の種類', 'Background type'));
    const colorBtn = h('button', { type: 'button', class: isImg ? '' : 'on' }, L('色', 'Color'));
    const imgBtn = h('button', { type: 'button', class: isImg ? 'on' : '' }, L('画像', 'Image'));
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
        this.message = L('画像が大きすぎます（20MBまで）', 'Image is too large (20 MB max)');
        return void this.render();
      }
      const id = newId('img');
      await putFile(id, f);
      this.change({ background: { kind: 'image', imageId: id, dim: 0.35 } });
    });
    const row = h('div', { class: 'row' }, h('span', { class: 'k' }, L('背景', 'Background')), seg, file);
    if (!isImg) {
      const picker = h('input', { type: 'color', value: a.bgColor.toLowerCase(), class: 'swatch' });
      picker.setAttribute('aria-label', L('背景の色', 'Background color'));
      picker.addEventListener('input', () => {
        const c = picker.value.toUpperCase();
        this.change({ bgColor: c, background: { kind: 'color', color: c } });
      });
      const text = h('input', { type: 'text', value: a.bgColor, class: 'hex', maxLength: 7, spellcheck: false });
      text.setAttribute('aria-label', L('背景の色（16進）', 'Background color (hex)'));
      text.addEventListener('change', () => {
        const v = text.value.trim().startsWith('#') ? text.value.trim() : `#${text.value.trim()}`;
        if (isHex(v)) this.change({ bgColor: v.toUpperCase(), background: { kind: 'color', color: v.toUpperCase() } });
        else text.value = a.bgColor;
      });
      row.append(picker, text);
    } else {
      const again = h('button', { type: 'button', class: 'btn small' }, L('別の画像', 'Change image'));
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
    return h('div', { class: 'row' }, h('label', { class: 'k', htmlFor: 'dim' }, L('画像の暗さ', 'Image dimming')), r, out);
  }

  private fontRow(): HTMLElement {
    const btn = h('button', { type: 'button', class: 'btn small' }, L('一覧から選ぶ', 'Choose'));
    btn.addEventListener('click', () => {
      this.view = 'fonts';
      this.message = '';
      this.body.scrollTop = 0;
      void this.render();
    });
    const cur = h('span', { class: 'font-cur' }, fontLabel(this.value.font));
    cur.style.fontFamily = fontFamily(this.value.font);
    return h('div', { class: 'row' }, h('span', { class: 'k' }, L('書体', 'Font')), cur, btn);
  }

  private fontButtons(): HTMLElement {
    const wrap = h('div', { class: 'row sub-row' });
    const w = window as WindowWithLocalFonts;
    if (typeof w.queryLocalFonts === 'function') {
      const btn = h('button', { type: 'button', class: 'btn small' }, L('この端末の書体を一覧に出す', 'Show fonts on this device'));
      btn.addEventListener('click', async () => {
        try {
          const list = await w.queryLocalFonts!();
          this.localFonts = [...new Set(list.map((f) => f.family))];
          this.message = L(`${this.localFonts.length}個の書体を一覧に足しました`, `Added ${this.localFonts.length} fonts to the list`);
        } catch (e) {
          this.message = L('書体の一覧を読めませんでした（ブラウザで許可されていない可能性があります）', 'Could not read the font list (the browser may not allow it)');
          console.warn(e);
        }
        void this.render();
      });
      wrap.append(btn);
    }
    const file = h('input', { type: 'file', accept: '.ttf,.otf,.woff,.woff2', hidden: true });
    const btn = h('button', { type: 'button', class: 'btn small' }, L('書体ファイルを読み込む', 'Import a font file'));
    btn.addEventListener('click', () => file.click());
    file.addEventListener('change', async () => {
      const f = file.files?.[0];
      if (!f) return;
      if (!FONT_EXT.test(f.name) || f.size > MAX_FILE) {
        this.message = L('書体ファイルは .ttf .otf .woff .woff2（20MBまで）を選んでください', 'Choose a .ttf, .otf, .woff or .woff2 file (20 MB max)');
        return void this.render();
      }
      try {
        const face = new FontFace('onsec-check', await f.arrayBuffer());
        await face.load();
      } catch {
        this.message = L('この書体ファイルは読めませんでした', 'Could not read this font file');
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
    sel.append(h('option', { value: 'none', textContent: L('なし', 'None') }));
    const groups = new Map<EffectGroup, HTMLOptGroupElement>();
    for (const d of EFFECTS) {
      let g = groups.get(d.group);
      if (!g) {
        g = h('optgroup', { label: effectGroupLabel(d.group) });
        groups.set(d.group, g);
        sel.append(g);
      }
      g.append(h('option', { value: d.id, textContent: d.name }));
    }
    sel.value = e.id;
    sel.addEventListener('change', () => this.setEffect({ id: sel.value as EffectSettings['id'] }));
    rows.push(h('div', { class: 'row' }, h('label', { class: 'k', htmlFor: 'fx' }, L('背景エフェクト', 'Background effect')), sel));
    if (!this.caps.webgl2) {
      rows.push(h('p', { class: 'note indent' }, L('この端末のブラウザは WebGL2 に対応していないため、背景エフェクトを使えません', 'This browser does not support WebGL2, so effects are unavailable')));
      return rows;
    }
    if (e.id === 'none') return rows;
    const def = EFFECTS.find((d) => d.id === e.id)!;
    rows.push(this.rangeRow('fx-strength', L('強さ', 'Strength'), 0, 100, 5, Math.round(e.strength * 100), '%', (v) => this.setEffect({ strength: v / 100 })));
    rows.push(this.rangeRow('fx-speed', L('速さ', 'Speed'), 25, 200, 25, Math.round(e.speed * 100), '%', (v) => this.setEffect({ speed: v / 100 })));
    // 色：数字と同じ／指定
    const same = e.color === null;
    const seg = h('div', { class: 'seg', role: 'group' });
    seg.setAttribute('aria-label', L('エフェクトの色', 'Effect color'));
    const sameBtn = h('button', { type: 'button', class: same ? 'on' : '' }, L('数字と同じ', 'Same as digits'));
    const pickBtn = h('button', { type: 'button', class: same ? '' : 'on' }, L('指定', 'Custom'));
    sameBtn.setAttribute('aria-pressed', String(same));
    pickBtn.setAttribute('aria-pressed', String(!same));
    sameBtn.addEventListener('click', () => this.setEffect({ color: null }));
    pickBtn.addEventListener('click', () => this.setEffect({ color: effectColor(this.value) }));
    seg.append(sameBtn, pickBtn);
    const colorRow = h('div', { class: 'row' }, h('span', { class: 'k' }, L('エフェクトの色', 'Effect color')), seg);
    if (!same) {
      const picker = h('input', { type: 'color', value: e.color!.toLowerCase(), class: 'swatch' });
      picker.setAttribute('aria-label', L('エフェクトの色を選ぶ', 'Pick effect color'));
      picker.addEventListener('input', () => this.setEffect({ color: picker.value.toUpperCase() }));
      colorRow.append(picker);
    }
    rows.push(colorRow);
    if (def.kind === 'points') {
      const ps = h('div', { class: 'seg', role: 'group' });
      ps.setAttribute('aria-label', L('粒子の数', 'Particles'));
      for (const n of PARTICLE_COUNTS) {
        const bt = h('button', { type: 'button', class: e.particles === n ? 'on' : '' }, L(n >= 10000 ? `${n / 10000}万` : `${n / 1000}千`, `${n / 1000}k`));
        bt.setAttribute('aria-pressed', String(e.particles === n));
        bt.addEventListener('click', () => this.setEffect({ particles: n }));
        ps.append(bt);
      }
      rows.push(h('div', { class: 'row' }, h('span', { class: 'k' }, L('粒子の数', 'Particles')), ps));
    }
    if (def.usesSecond) rows.push(this.checkRow('fx-sec', L('正しい秒に合わせて動かす', 'Move on the exact second'), e.syncToSecond, (v) => this.setEffect({ syncToSecond: v })));
    rows.push(this.checkRow('fx-low', L('省電力（1秒に30コマまで）', 'Power saving (30 fps max)'), e.lowPower, (v) => this.setEffect({ lowPower: v })));
    if (this.caps.floatEffects)
      rows.push(this.checkRow('fx-float', L('フロート表示の小窓にも出す', 'Show in the floating window'), e.inFloat, (v) => this.setEffect({ inFloat: v })));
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

  /** 2〜3択のボタン */
  private segRow<T extends string>(label: string, options: readonly [T, string][], value: T, commit: (v: T) => void): HTMLElement {
    const seg = h('div', { class: 'seg', role: 'group' });
    seg.setAttribute('aria-label', label);
    for (const [v, text] of options) {
      const btn = h('button', { type: 'button', class: v === value ? 'on' : '' }, text);
      btn.setAttribute('aria-pressed', String(v === value));
      btn.addEventListener('click', () => commit(v));
      seg.append(btn);
    }
    return h('div', { class: 'row' }, h('span', { class: 'k' }, label), seg);
  }

  /** 表示の形（デジタル／アナログ）、アナログの文字盤と秒針、時刻の表し方 */
  private displayRows(): HTMLElement[] {
    const a = this.value;
    const rows: HTMLElement[] = [
      this.segRow(L('表示', 'Display'), [['digital', L('デジタル', 'Digital')], ['analog', L('アナログ', 'Analog')]] as const, a.display, (v) => this.change({ display: v })),
    ];
    if (a.display === 'analog') {
      const tile = (f: (typeof ANALOG_FACES)[number]) => {
        const on = f.id === a.analogFace;
        const btn = h('button', { class: on ? 'tpl face on' : 'tpl face', type: 'button' });
        if (f.photo) {
          // 実物風は画像が大きいので、一覧では縮めた見本の1枚だけを読む（選んだときに本物を読む）
          btn.append(h('img', { src: photoUrl(f.photo.dir, 'thumb'), alt: '', className: 'face-thumb', decoding: 'async', loading: 'lazy' }));
        } else {
          const preview = new AnalogClock(document);
          preview.setFace(f.id);
          preview.update({ y: 2026, mo: 1, d: 1, wd: 4, h: 10, mi: 8, s: 36 }, 0, 'tick', a.hourFormat, true);
          btn.append(preview.svg);
        }
        btn.append(h('span', { class: 'tpl-label' }, f.label));
        btn.setAttribute('aria-label', L(`文字盤「${f.label}」にする`, `Use dial ${f.label}`));
        btn.setAttribute('aria-pressed', String(on));
        btn.addEventListener('click', () => this.change({ analogFace: f.id }));
        return btn;
      };
      rows.push(h('p', { class: 'sec' }, L('文字盤', 'Dials')));
      rows.push(h('div', { class: 'tpl-grid face-grid' }, ...ANALOG_FACES.filter((f) => !f.photo).map(tile)));
      rows.push(h('p', { class: 'sec' }, L('実物風', 'Realistic')));
      rows.push(h('p', { class: 'note' }, L('画像で描いた文字盤です。色の設定は効きません（背景とエフェクトは効きます）。', 'These dials are images. Color settings do not apply (background and effects do).')));
      rows.push(h('div', { class: 'tpl-grid face-grid' }, ...ANALOG_FACES.filter((f) => f.photo).map(tile)));
      rows.push(
        this.segRow(L('秒針の動き', 'Second hand'), [['tick', L('1秒ごと', 'Tick')], ['sweep', L('なめらか', 'Sweep')]] as const, a.secondMotion, (v) =>
          this.change({ secondMotion: v }),
        ),
      );
    }
    const sel = h('select', { id: 'hourfmt', class: 'sel' });
    for (const [v, t] of [['h24', L('24時間', '24-hour')], ['h12en', L('12時間（AM・PM）', '12-hour (AM/PM)')], ['h12ja', L('12時間（午前・午後）', '12-hour (午前/午後)')]] as const)
      sel.append(h('option', { value: v, textContent: t }));
    sel.value = a.hourFormat;
    sel.addEventListener('change', () => this.change({ hourFormat: sel.value as HourFormat }));
    rows.push(h('div', { class: 'row' }, h('label', { class: 'k', htmlFor: 'hourfmt' }, L('時刻の表し方', 'Time format')), sel));
    rows.push(this.zoneRow());
    return rows;
  }

  /** 時刻の地域。最初は端末の地域。日本時間・UTC・ほかの地域に固定できる（見た目とは別に保存する） */
  private zoneRow(): HTMLElement {
    const sel = h('select', { id: 'tz', class: 'sel' });
    const now = Date.now();
    sel.append(h('option', { value: 'device', textContent: L(`この端末の地域（${zoneLabel(deviceZone(), now)}）`, `This device (${zoneLabel(deviceZone(), now)})`) }));
    const fixed = ['Asia/Tokyo', 'UTC'];
    for (const z of fixed) sel.append(h('option', { value: z, textContent: zoneLabel(z, now) }));
    const others = h('optgroup', { label: L('ほかの地域', 'Other regions') });
    for (const z of zoneList()) if (!fixed.includes(z)) others.append(h('option', { value: z, textContent: z.replace(/_/g, ' ') }));
    sel.append(others);
    sel.value = currentChoice();
    sel.addEventListener('change', () => setChoice(sel.value));
    return h('div', { class: 'row' }, h('label', { class: 'k', htmlFor: 'tz' }, L('時刻の地域', 'Time zone')), sel);
  }

  private transitionRow(): HTMLElement {
    const sel = h('select', { id: 'tr', class: 'sel' });
    for (const t of TRANSITIONS) sel.append(h('option', { value: t, textContent: TRANSITION_LABEL[t] }));
    sel.value = this.value.transition;
    sel.addEventListener('change', () => this.change({ transition: sel.value as Transition }));
    return h('div', { class: 'row' }, h('label', { class: 'k', htmlFor: 'tr' }, L('数字の切り替わり', 'Digit transition')), sel);
  }

  private weightRow(): HTMLElement {
    const r = h('input', { type: 'range', min: '100', max: '900', step: '100', value: String(this.value.weight), id: 'weight' });
    const out = h('span', { class: 'val' }, String(this.value.weight));
    r.addEventListener('input', () => {
      out.textContent = r.value;
    });
    r.addEventListener('change', () => this.change({ weight: Number(r.value) }));
    return h('div', { class: 'row' }, h('label', { class: 'k', htmlFor: 'weight' }, L('太さ', 'Weight')), r, out);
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

/** 切り替わり方と、端末に合わせたエフェクトの設定を除いて同じ見た目か */
function sameLook(a: Appearance, b: Appearance): boolean {
  const pick = (x: Appearance) => [x.digit, x.separator, x.sub, x.warn, x.stop, x.bgColor, JSON.stringify(x.background), JSON.stringify(x.font), x.weight, x.effect.id, x.effect.id === 'none' ? '' : `${x.effect.strength}/${x.effect.color}`];
  return JSON.stringify(pick(a)) === JSON.stringify(pick(b));
}
