// 見た目の設定を document に反映する（メイン画面とフロート表示の小窓の両方で使う）
import { type Appearance, fontFamily } from './appearance';
import { ensureBundledFont } from './fontLoader';
import { getFile } from './store';

/** 背景画像の blob URL（id ごとに1つだけ作る） */
const imageUrls = new Map<string, string>();
export async function imageUrl(id: string): Promise<string | null> {
  const hit = imageUrls.get(id);
  if (hit) return hit;
  const blob = await getFile(id);
  if (!blob) return null;
  const url = URL.createObjectURL(blob);
  imageUrls.set(id, url);
  return url;
}

/** 読み込んだ書体ファイルを、その window に登録する（window ごとに別に登録が要る） */
const registered = new WeakMap<Document, Set<string>>();
export async function ensureFileFont(win: Window, a: Appearance): Promise<void> {
  if (a.font.kind !== 'file') return;
  const doc = win.document;
  const set = registered.get(doc) ?? new Set<string>();
  registered.set(doc, set);
  if (set.has(a.font.fileId)) return;
  const blob = await getFile(a.font.fileId);
  if (!blob) throw new Error('読み込んだ書体ファイルが見つかりません。もう一度読み込んでください');
  const FF = (win as Window & typeof globalThis).FontFace;
  const face = new FF(a.font.family, await blob.arrayBuffer(), { weight: '100 900' });
  await face.load();
  doc.fonts.add(face);
  set.add(a.font.fileId);
}

export async function applyAppearance(win: Window, a: Appearance): Promise<void> {
  const s = win.document.documentElement.style;
  s.setProperty('--digit', a.digit);
  s.setProperty('--sep', a.separator);
  s.setProperty('--sub', a.sub);
  s.setProperty('--warn', a.warn);
  s.setProperty('--stop', a.stop);
  s.setProperty('--font', fontFamily(a.font));
  s.setProperty('--weight', String(a.weight));
  if (a.background.kind === 'color') {
    s.setProperty('--bg', a.background.color);
    s.setProperty('--bg-image', 'none');
    s.setProperty('--bg-dim', '0');
  } else {
    s.setProperty('--bg', a.bgColor);
    const url = await imageUrl(a.background.imageId);
    s.setProperty('--bg-image', url ? `url("${url}")` : 'none');
    s.setProperty('--bg-dim', String(a.background.dim));
  }
  try {
    if (a.font.kind === 'bundled') await ensureBundledFont(win, a.font.name);
    else await ensureFileFont(win, a);
  } catch (e) {
    // 読めないあいだは予備の書体（Inter）で表示が続く。理由は開発者向けに残す
    console.warn(e);
  }
}

/** 画像の平均の色（小さく縮めて平均を取る） */
export async function averageColor(url: string): Promise<[number, number, number]> {
  const img = new Image();
  img.src = url;
  await img.decode();
  const c = document.createElement('canvas');
  c.width = 32;
  c.height = 32;
  const ctx = c.getContext('2d');
  if (!ctx) throw new Error('画像の明るさを測れませんでした');
  ctx.drawImage(img, 0, 0, 32, 32);
  const d = ctx.getImageData(0, 0, 32, 32).data;
  let r = 0, g = 0, b = 0;
  for (let i = 0; i < d.length; i += 4) {
    r += d[i]!;
    g += d[i + 1]!;
    b += d[i + 2]!;
  }
  const n = d.length / 4;
  return [r / n, g / n, b / n];
}
