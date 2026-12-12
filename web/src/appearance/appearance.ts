// 見た目の設定：型、初期値、テンプレート、見分けやすさ（コントラスト比）の計算
import { L } from '../i18n';
import type { HourFormat } from '../clock/format';
import { FONTS, type FontDef } from './fontCatalog';

/** 同梱書体の id（一覧は fontCatalog.ts）。'Inter' 'JetBrains Mono' 'Noto Sans JP' 'DSEG7' は前からある id */
export type BundledFont = string;

export type FontChoice =
  | { kind: 'bundled'; name: BundledFont }
  | { kind: 'local'; family: string }
  | { kind: 'file'; fileId: string; family: string; label: string };

export type Background = { kind: 'color'; color: string } | { kind: 'image'; imageId: string; dim: number };

/** 背景エフェクトの種類（一覧は effects/catalog.ts） */
export const EFFECT_IDS = [
  'ripple', 'swell', 'contour', 'aurora', 'caustic',
  'moire', 'pulse', 'hex', 'voronoi', 'scan', 'radial', 'stripes',
  'flow', 'stars', 'galaxy', 'snow', 'surface', 'attract',
  'gradient', 'bokeh',
] as const;
export type EffectId = (typeof EFFECT_IDS)[number];
export const PARTICLE_COUNTS = [5000, 20000, 50000] as const;
export type ParticleCount = (typeof PARTICLE_COUNTS)[number];

export type EffectSettings = {
  id: EffectId | 'none';
  strength: number; // 0〜1
  speed: number; // 0.25〜2（1が標準）
  color: string | null; // null は数字の色と同じ
  particles: ParticleCount;
  syncToSecond: boolean; // 正しい秒に合わせて動かす（秒に関係する種類だけ効く）
  lowPower: boolean; // 30コマ／秒に抑える
  inFloat: boolean; // フロート表示の小窓にも出す
};

export const TRANSITIONS = ['instant', 'fade', 'slide', 'roll', 'blur'] as const;
export type Transition = (typeof TRANSITIONS)[number];
export const TRANSITION_LABEL: Record<Transition, string> = {
  instant: L('瞬時', 'Instant'),
  fade: L('クロスフェード', 'Crossfade'),
  slide: L('スライド', 'Slide'),
  roll: L('ロール', 'Roll'),
  blur: L('ぼかし', 'Blur'),
};

/** 表示の形 */
export type DisplayMode = 'digital' | 'analog';
/** アナログの文字盤（一覧は clock/analogFaces.ts） */
export const ANALOG_FACE_IDS = [
  'station', 'countdown', 'minimal', 'roman', 'numerals', 'bold',
  'dotsec', 'radar', 'quarter', 'h24', 'dual', 'outline',
  // 実物風（Blender で描いた画像。色の設定は効かない）
  'photo-studio', 'photo-steel', 'photo-glass',
] as const;
export type AnalogFaceId = (typeof ANALOG_FACE_IDS)[number];
/** 秒針の動き：1秒ごと（正しい秒の瞬間に1目盛り）／なめらか */
export type SecondMotion = 'tick' | 'sweep';
export const HOUR_FORMATS = ['h24', 'h12en', 'h12ja'] as const;
export type { HourFormat };

export type Appearance = {
  digit: string;
  separator: string;
  sub: string;
  warn: string;
  stop: string;
  bgColor: string; // 画像のときも、読み込み中や画像の外側に使う
  background: Background;
  font: FontChoice;
  weight: number;
  effect: EffectSettings;
  transition: Transition;
  display: DisplayMode;
  analogFace: AnalogFaceId;
  secondMotion: SecondMotion;
  hourFormat: HourFormat;
};

export const DEFAULT_EFFECT: EffectSettings = {
  id: 'none',
  strength: 0.6,
  speed: 1,
  color: null,
  particles: 20000,
  syncToSecond: true,
  lowPower: false,
  inFloat: false,
};

export const DEFAULT: Appearance = {
  digit: '#E8E6E1',
  separator: '#8A8D90',
  sub: '#8A8D90',
  warn: '#E0A82E',
  stop: '#E5484D',
  bgColor: '#0B0C0D',
  background: { kind: 'color', color: '#0B0C0D' },
  font: { kind: 'bundled', name: 'Inter' },
  weight: 600,
  effect: DEFAULT_EFFECT,
  transition: 'slide',
  display: 'digital',
  analogFace: 'station',
  secondMotion: 'tick',
  hourFormat: 'h24',
};

/** テンプレート1つ分の値から Appearance を作る（切り替わり方は使う人が選んだものを残すので、ここでは初期値） */
function tpl(
  id: string,
  label: string,
  v: { digit: string; separator: string; sub: string; warn: string; stop: string; bg: string; font: BundledFont; weight: number; effect: EffectSettings },
): { id: string; label: string; value: Appearance } {
  return {
    id,
    label,
    value: {
      digit: v.digit,
      separator: v.separator,
      sub: v.sub,
      warn: v.warn,
      stop: v.stop,
      bgColor: v.bg,
      background: { kind: 'color', color: v.bg },
      font: { kind: 'bundled', name: v.font },
      weight: v.weight,
      effect: v.effect,
      transition: DEFAULT.transition,
      display: DEFAULT.display,
      analogFace: DEFAULT.analogFace,
      secondMotion: DEFAULT.secondMotion,
      hourFormat: DEFAULT.hourFormat,
    },
  };
}

/** テンプレート20個（docs/templates.md）。1つ押すと色・背景・書体・太さ・背景エフェクトがまとめて変わる */
export const TEMPLATES: readonly { id: string; label: string; value: Appearance }[] = [
  tpl('standard', L('標準', 'Standard'), { digit: '#E8E6E1', separator: '#8A8D90', sub: '#8A8D90', warn: '#E0A82E', stop: '#E5484D', bg: '#0B0C0D', font: 'Inter', weight: 600, effect: DEFAULT_EFFECT }),
  tpl('light', L('白地', 'Light'), { digit: '#111111', separator: '#9A9890', sub: '#6B6A66', warn: '#A86A00', stop: '#C8262C', bg: '#F2F0EB', font: 'Inter', weight: 600, effect: DEFAULT_EFFECT }),
  tpl('seg', L('7セグ 琥珀', '7-seg Amber'), { digit: '#FF9F1C', separator: '#FF9F1C', sub: '#A07A45', warn: '#E0A82E', stop: '#E5484D', bg: '#000000', font: 'DSEG7', weight: 700, effect: DEFAULT_EFFECT }),
  tpl('seg-red', L('7セグ 赤', '7-seg Red'), { digit: '#FF2A2A', separator: '#FF2A2A', sub: '#9A4A4A', warn: '#E0A82E', stop: '#E5484D', bg: '#070000', font: 'DSEG7', weight: 700, effect: DEFAULT_EFFECT }),
  tpl('seg-green', L('7セグ 緑', '7-seg Green'), { digit: '#3DFF6E', separator: '#3DFF6E', sub: '#4F9A63', warn: '#E0A82E', stop: '#E5484D', bg: '#000805', font: 'DSEG7 Modern', weight: 700, effect: DEFAULT_EFFECT }),
  tpl('nixie', L('ニキシー管', 'Nixie'), { digit: '#FF8A2A', separator: '#B5561A', sub: '#9A6A4A', warn: '#E0A82E', stop: '#E5484D', bg: '#120703', font: 'Big Shoulders Display', weight: 300, effect: { ...DEFAULT_EFFECT, id: 'bokeh', strength: 0.5, color: '#FF7A1A' } }),
  tpl('studio', L('スタジオ', 'Studio'), { digit: '#FF3B30', separator: '#FF3B30', sub: '#9A5A55', warn: '#E0A82E', stop: '#E5484D', bg: '#000000', font: 'Michroma', weight: 400, effect: { ...DEFAULT_EFFECT, id: 'radial', strength: 0.4, color: '#FF3B30' } }),
  tpl('broadcast', L('放送卓', 'Broadcast'), { digit: '#5CE1FF', separator: '#2F8CA6', sub: '#5B8A99', warn: '#E0A82E', stop: '#E5484D', bg: '#040A12', font: 'Orbitron', weight: 600, effect: { ...DEFAULT_EFFECT, id: 'scan', strength: 0.6, color: '#5CE1FF' } }),
  tpl('terminal', L('端末', 'Terminal'), { digit: '#33FF66', separator: '#1FA845', sub: '#3C9A55', warn: '#E0A82E', stop: '#E5484D', bg: '#020904', font: 'VT323', weight: 400, effect: { ...DEFAULT_EFFECT, id: 'scan', strength: 0.5, color: '#33FF66' } }),
  tpl('pixel', L('ピクセル', 'Pixel'), { digit: '#FFD84A', separator: '#FF7A59', sub: '#9AA3C7', warn: '#E0A82E', stop: '#E5484D', bg: '#0E1633', font: 'Press Start 2P', weight: 400, effect: { ...DEFAULT_EFFECT, id: 'stars', strength: 0.45, color: '#FFFFFF' } }),
  tpl('deep-sea', L('深海', 'Deep Sea'), { digit: '#C8F3F2', separator: '#5FA9AE', sub: '#5F8F95', warn: '#E0A82E', stop: '#E5484D', bg: '#03141C', font: 'Manrope', weight: 300, effect: { ...DEFAULT_EFFECT, id: 'caustic', strength: 0.8, color: '#3FC1C9' } }),
  tpl('aurora', L('オーロラ', 'Aurora'), { digit: '#EFFBF6', separator: '#7FD6B8', sub: '#7FA59A', warn: '#E0A82E', stop: '#E5484D', bg: '#03100D', font: 'Outfit', weight: 200, effect: { ...DEFAULT_EFFECT, id: 'aurora', strength: 1, color: '#4FE0B0' } }),
  tpl('starry', L('星空', 'Starry Sky'), { digit: '#FFFFFF', separator: '#8C93B0', sub: '#8C93B0', warn: '#E0A82E', stop: '#E5484D', bg: '#05070F', font: 'Sora', weight: 200, effect: { ...DEFAULT_EFFECT, id: 'galaxy', strength: 0.5, color: '#C9D4FF' } }),
  tpl('snow', L('雪', 'Snow'), { digit: '#F4F7FA', separator: '#9FB0C2', sub: '#9FB0C2', warn: '#E0A82E', stop: '#E5484D', bg: '#1A2330', font: 'Quicksand', weight: 500, effect: { ...DEFAULT_EFFECT, id: 'snow', strength: 0.45, color: '#FFFFFF' } }),
  tpl('ink', L('紙と墨', 'Paper & Ink'), { digit: '#161514', separator: '#8C857A', sub: '#6E685E', warn: '#A86A00', stop: '#C8262C', bg: '#EFE9DD', font: 'Instrument Serif', weight: 400, effect: DEFAULT_EFFECT }),
  tpl('gold', L('金と緑', 'Gold & Green'), { digit: '#D9B45B', separator: '#8E7A45', sub: '#8E9A85', warn: '#E0A82E', stop: '#E5484D', bg: '#0D2A20', font: 'Playfair Display', weight: 600, effect: { ...DEFAULT_EFFECT, id: 'gradient', strength: 0.4, color: '#D9B45B' } }),
  tpl('neon', L('ネオン', 'Neon'), { digit: '#FF3D7F', separator: '#3DE0FF', sub: '#9A8A9A', warn: '#E0A82E', stop: '#E5484D', bg: '#07070A', font: 'Unbounded', weight: 600, effect: { ...DEFAULT_EFFECT, id: 'flow', strength: 0.45, color: '#FF3D7F' } }),
  tpl('high-vis', L('高視認', 'High Vis'), { digit: '#111111', separator: '#111111', sub: '#3A3000', warn: '#7A3E00', stop: '#A3001B', bg: '#FFC400', font: 'Anton', weight: 400, effect: DEFAULT_EFFECT }),
  tpl('outdoor', L('屋外', 'Outdoor'), { digit: '#FFFFFF', separator: '#FFFFFF', sub: '#B0B0B0', warn: '#E0A82E', stop: '#E5484D', bg: '#000000', font: 'Bebas Neue', weight: 400, effect: DEFAULT_EFFECT }),
  tpl('drafting', L('製図', 'Drafting'), { digit: '#E6E1D3', separator: '#8A8478', sub: '#8A8478', warn: '#E0A82E', stop: '#E5484D', bg: '#161513', font: 'IBM Plex Mono', weight: 500, effect: { ...DEFAULT_EFFECT, id: 'contour', strength: 0.6, color: '#E6E1D3' } }),
];

/** 前からある4書体の CSS 上の名前（main.ts と fonts.css で起動時に読み込む） */
const PRELOADED_FAMILY: Record<string, string> = {
  Inter: 'Inter Variable',
  'JetBrains Mono': 'JetBrains Mono Variable',
  'Noto Sans JP': 'Noto Sans JP Variable',
  DSEG7: 'DSEG7 Classic',
};

export const fontDef = (id: string): FontDef | undefined => FONTS.find((f) => f.id === id);

/** 同梱書体の CSS 上の名前。あとから読み込む書体は他と重ならない名前にする */
export function bundledFamily(id: BundledFont): string {
  return PRELOADED_FAMILY[id] ?? `onsec-font-${id.replace(/[^0-9A-Za-z]+/g, '-')}`;
}

export function fontFamily(f: FontChoice): string {
  const name = f.kind === 'bundled' ? bundledFamily(f.name) : f.family;
  return `"${name.replace(/["\\]/g, '')}", "Inter Variable", sans-serif`;
}

export function fontLabel(f: FontChoice): string {
  if (f.kind === 'bundled') return f.name === 'Inter' ? L('Inter（標準）', 'Inter (default)') : (fontDef(f.name)?.label ?? f.name);
  if (f.kind === 'local') return L(`${f.family}（この端末）`, `${f.family} (this device)`);
  return L(`${f.label}（読み込んだ書体）`, `${f.label} (imported)`);
}

const HEX = /^#[0-9a-fA-F]{6}$/;
export const isHex = (s: unknown): s is string => typeof s === 'string' && HEX.test(s);

/** 保存されていた値を検証しながら読み戻す。壊れた所は初期値で埋める */
export function sanitize(raw: unknown): Appearance {
  const r = (raw && typeof raw === 'object' ? raw : {}) as Record<string, unknown>;
  const color = (k: keyof Appearance): string => (isHex(r[k]) ? (r[k] as string) : (DEFAULT[k] as string));
  const out: Appearance = {
    digit: color('digit'),
    separator: color('separator'),
    sub: color('sub'),
    warn: color('warn'),
    stop: color('stop'),
    bgColor: color('bgColor'),
    background: DEFAULT.background,
    font: DEFAULT.font,
    weight: typeof r.weight === 'number' && r.weight >= 100 && r.weight <= 900 ? Math.round(r.weight) : DEFAULT.weight,
    effect: sanitizeEffect(r.effect),
    // この項目がない古い設定は、今までどおりの「瞬時」で読み込む
    transition: TRANSITIONS.includes(r.transition as Transition)
      ? (r.transition as Transition)
      : raw && typeof raw === 'object'
        ? 'instant'
        : DEFAULT.transition,
    display: r.display === 'analog' ? 'analog' : 'digital',
    analogFace: ANALOG_FACE_IDS.includes(r.analogFace as AnalogFaceId) ? (r.analogFace as AnalogFaceId) : DEFAULT.analogFace,
    secondMotion: r.secondMotion === 'sweep' ? 'sweep' : 'tick',
    hourFormat: HOUR_FORMATS.includes(r.hourFormat as HourFormat) ? (r.hourFormat as HourFormat) : DEFAULT.hourFormat,
  };
  const bg = r.background as Record<string, unknown> | undefined;
  if (bg?.kind === 'color' && isHex(bg.color)) out.background = { kind: 'color', color: bg.color };
  else if (bg?.kind === 'image' && typeof bg.imageId === 'string' && typeof bg.dim === 'number')
    out.background = { kind: 'image', imageId: bg.imageId, dim: Math.min(0.8, Math.max(0, bg.dim)) };
  const f = r.font as Record<string, unknown> | undefined;
  if (f?.kind === 'bundled' && typeof f.name === 'string' && fontDef(f.name))
    out.font = { kind: 'bundled', name: f.name as BundledFont };
  else if (f?.kind === 'local' && typeof f.family === 'string' && f.family) out.font = { kind: 'local', family: f.family };
  else if (f?.kind === 'file' && typeof f.fileId === 'string' && typeof f.family === 'string' && typeof f.label === 'string')
    out.font = { kind: 'file', fileId: f.fileId, family: f.family, label: f.label };
  return out;
}

const clamp = (v: unknown, lo: number, hi: number, d: number): number =>
  typeof v === 'number' && Number.isFinite(v) ? Math.min(hi, Math.max(lo, v)) : d;

function sanitizeEffect(raw: unknown): EffectSettings {
  const e = (raw && typeof raw === 'object' ? raw : {}) as Record<string, unknown>;
  const d = DEFAULT_EFFECT;
  return {
    id: EFFECT_IDS.includes(e.id as EffectId) ? (e.id as EffectId) : 'none',
    strength: clamp(e.strength, 0, 1, d.strength),
    speed: clamp(e.speed, 0.25, 2, d.speed),
    color: isHex(e.color) ? e.color : null,
    particles: PARTICLE_COUNTS.includes(e.particles as ParticleCount) ? (e.particles as ParticleCount) : d.particles,
    syncToSecond: typeof e.syncToSecond === 'boolean' ? e.syncToSecond : d.syncToSecond,
    lowPower: typeof e.lowPower === 'boolean' ? e.lowPower : d.lowPower,
    inFloat: typeof e.inFloat === 'boolean' ? e.inFloat : d.inFloat,
  };
}

/** エフェクトの色（指定がなければ数字の色） */
export const effectColor = (a: Appearance): string => a.effect.color ?? a.digit;

/**
 * エフェクトがいちばん明るく光った所の色。
 * どの種類も背景から指定色へ「明るさの値 × 強さ」だけ寄せて描き、明るさの値は最大でおよそ 0.5（catalog.ts の決まり）。
 */
export const EFFECT_PEAK = 0.5;
export function effectPeakRgb(
  bg: readonly [number, number, number],
  fx: readonly [number, number, number],
  strength: number,
): [number, number, number] {
  const k = EFFECT_PEAK * strength;
  return bg.map((c, i) => c + (fx[i]! - c) * k) as [number, number, number];
}

// ---- 見分けやすさ（WCAG のコントラスト比） ----
function channel(c: number): number {
  const x = c / 255;
  return x <= 0.04045 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4;
}
export function hexToRgb(hex: string): [number, number, number] {
  return [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16)) as [number, number, number];
}
export function luminance([r, g, b]: readonly [number, number, number]): number {
  return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b);
}
export function contrastRatio(l1: number, l2: number): number {
  const [a, b] = l1 > l2 ? [l1, l2] : [l2, l1];
  return (a + 0.05) / (b + 0.05);
}
/** これ未満なら「読みにくい」と知らせる */
export const MIN_CONTRAST = 4.5;

/** 画像の平均の明るさ（0〜1 の相対輝度）に黒を dim の割合で重ねたときの明るさ */
export function dimmedLuminance(avgRgb: readonly [number, number, number], dim: number): number {
  return luminance(avgRgb.map((c) => c * (1 - dim)) as [number, number, number]);
}
