// 同梱書体を、選ばれたときにだけ読み込む（window ごとに登録が要るので、document ごとに覚えておく）
import { type BundledFont, bundledFamily, fontDef } from './appearance';

const loading = new WeakMap<Document, Map<string, Promise<void>>>();

export function ensureBundledFont(win: Window, id: BundledFont): Promise<void> {
  const def = fontDef(id);
  if (!def) return Promise.reject(new Error(`書体「${id}」は一覧にありません`));
  if (def.preloaded) return Promise.resolve();
  const doc = win.document;
  const map = loading.get(doc) ?? new Map<string, Promise<void>>();
  loading.set(doc, map);
  const hit = map.get(id);
  if (hit) return hit;
  const FF = (win as Window & typeof globalThis).FontFace;
  const family = bundledFamily(id);
  const p = Promise.all(
    def.faces.map(async (f) => {
      // フロート表示の小窓（about:blank）でも同じ所から読めるように、メイン画面の URL を基準に絶対の URL にする
      const url = new URL(f.url, globalThis.location.href).href;
      const face = new FF(family, `url("${url}") format("woff2")`, { weight: f.weight, display: 'swap' });
      doc.fonts.add(face);
      await face.load();
    }),
  ).then(
    () => undefined,
    (e: unknown) => {
      // 失敗したら次にもう一度試せるようにする
      map.delete(id);
      throw new Error(`書体「${def.label}」を読み込めませんでした（電波の届く所でもう一度選んでください）`, { cause: e });
    },
  );
  map.set(id, p);
  return p;
}
