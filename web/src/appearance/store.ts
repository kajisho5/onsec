// 見た目の設定の保存。設定そのものは localStorage、背景画像や書体ファイルは IndexedDB に入れる。
import { type Appearance, DEFAULT, sanitize } from './appearance';

const KEY = 'onsec.appearance.v1';
const SLOT_KEY = (i: number) => `onsec.slot${i}.v1`;
export const SLOT_COUNT = 3;

export function loadAppearance(): Appearance {
  const s = localStorage.getItem(KEY);
  if (s === null) return DEFAULT;
  try {
    return sanitize(JSON.parse(s));
  } catch {
    // 壊れた保存値は使えないので初期値に戻す（理由をコンソールに残す）
    console.warn('保存されていた見た目の設定が読めなかったため、初期値に戻しました');
    return sanitize(null);
  }
}
export function saveAppearance(a: Appearance): void {
  localStorage.setItem(KEY, JSON.stringify(a));
}
export function loadSlot(i: number): Appearance | null {
  const s = localStorage.getItem(SLOT_KEY(i));
  if (s === null) return null;
  try {
    return sanitize(JSON.parse(s));
  } catch {
    console.warn(`保存${i + 1}の設定が読めませんでした`);
    return null;
  }
}
export function saveSlot(i: number, a: Appearance): void {
  localStorage.setItem(SLOT_KEY(i), JSON.stringify(a));
}

// ---- IndexedDB（ファイル置き場） ----
const DB = 'onsec';
const STORE = 'files';
function open(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open(DB, 1);
    req.onupgradeneeded = () => req.result.createObjectStore(STORE);
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
}
async function tx<T>(mode: IDBTransactionMode, fn: (s: IDBObjectStore) => IDBRequest<T>): Promise<T> {
  const db = await open();
  try {
    return await new Promise<T>((resolve, reject) => {
      const req = fn(db.transaction(STORE, mode).objectStore(STORE));
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => reject(req.error);
    });
  } finally {
    db.close();
  }
}
export const putFile = (id: string, blob: Blob): Promise<IDBValidKey> => tx('readwrite', (s) => s.put(blob, id));
export const getFile = (id: string): Promise<Blob | undefined> => tx('readonly', (s) => s.get(id) as IDBRequest<Blob | undefined>);
export const deleteFile = (id: string): Promise<undefined> => tx('readwrite', (s) => s.delete(id) as IDBRequest<undefined>);
export const newId = (prefix: string): string => `${prefix}-${crypto.randomUUID()}`;

const allKeys = (): Promise<IDBValidKey[]> => tx('readonly', (s) => s.getAllKeys());

/** どの設定（今の設定・保存1〜3）からも使われていないファイルを消す */
export async function collectGarbage(inUse: readonly Appearance[]): Promise<void> {
  const used = new Set<string>();
  for (const a of inUse) {
    if (a.background.kind === 'image') used.add(a.background.imageId);
    if (a.font.kind === 'file') used.add(a.font.fileId);
  }
  for (const k of await allKeys()) if (typeof k === 'string' && !used.has(k)) await deleteFile(k);
}
