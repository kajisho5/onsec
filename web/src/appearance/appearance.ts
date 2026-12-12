// 見た目の設定：型、初期値、プリセット、見分けやすさ（コントラスト比）の計算

export type BundledFont = 'Inter' | 'JetBrains Mono' | 'Noto Sans JP' | 'DSEG7';

export type FontChoice =
  | { kind: 'bundled'; name: BundledFont }
  | { kind: 'local'; family: string }
  | { kind: 'file'; fileId: string; family: string; label: string };

export type Background = { kind: 'color'; color: string } | { kind: 'image'; imageId: string; dim: number };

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
};

export const PRESETS: readonly { id: string; label: string; value: Appearance }[] = [
  { id: 'standard', label: '標準', value: DEFAULT },
  {
    id: 'light',
    label: '白地',
    value: {
      ...DEFAULT,
      digit: '#111111',
      separator: '#9A9890',
      sub: '#6B6A66',
      warn: '#A86A00',
      stop: '#C8262C',
      bgColor: '#F2F0EB',
      background: { kind: 'color', color: '#F2F0EB' },
    },
  },
  {
    id: 'seg',
    label: '7セグ',
    value: {
      ...DEFAULT,
      digit: '#FF9F1C',
      separator: '#FF9F1C',
      sub: '#A07A45',
      bgColor: '#000000',
      background: { kind: 'color', color: '#000000' },
      font: { kind: 'bundled', name: 'DSEG7' },
      weight: 700,
    },
  },
];

/** 同梱書体の CSS 上の名前 */
export const BUNDLED_FAMILY: Record<BundledFont, string> = {
  Inter: 'Inter Variable',
  'JetBrains Mono': 'JetBrains Mono Variable',
  'Noto Sans JP': 'Noto Sans JP Variable',
  DSEG7: 'DSEG7 Classic',
};

export function fontFamily(f: FontChoice): string {
  const name = f.kind === 'bundled' ? BUNDLED_FAMILY[f.name] : f.family;
  return `"${name.replace(/["\\]/g, '')}", "Inter Variable", sans-serif`;
}

export function fontLabel(f: FontChoice): string {
  if (f.kind === 'bundled') return f.name === 'Inter' ? 'Inter（標準）' : f.name === 'DSEG7' ? '7セグ（DSEG7）' : f.name;
  if (f.kind === 'local') return `${f.family}（この端末）`;
  return `${f.label}（読み込んだ書体）`;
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
  };
  const bg = r.background as Record<string, unknown> | undefined;
  if (bg?.kind === 'color' && isHex(bg.color)) out.background = { kind: 'color', color: bg.color };
  else if (bg?.kind === 'image' && typeof bg.imageId === 'string' && typeof bg.dim === 'number')
    out.background = { kind: 'image', imageId: bg.imageId, dim: Math.min(0.8, Math.max(0, bg.dim)) };
  const f = r.font as Record<string, unknown> | undefined;
  if (f?.kind === 'bundled' && typeof f.name === 'string' && f.name in BUNDLED_FAMILY)
    out.font = { kind: 'bundled', name: f.name as BundledFont };
  else if (f?.kind === 'local' && typeof f.family === 'string' && f.family) out.font = { kind: 'local', family: f.family };
  else if (f?.kind === 'file' && typeof f.fileId === 'string' && typeof f.family === 'string' && typeof f.label === 'string')
    out.font = { kind: 'file', fileId: f.fileId, family: f.family, label: f.label };
  return out;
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
