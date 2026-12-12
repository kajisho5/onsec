# onsec 詳細設計書（案）

現場オペレーター向けに、ネットで合わせた正確な日本時間を秒まで大きく出す時計。
ステータス：**実装済み**（2026-12-12 承認。メイン画面は案A、React なしの TypeScript で実装）。

## 0. 置き場所の提案（1行）
TOOL POCKET は今のセッションから見つけられなかった（未確認）ため、時刻を返す小さなサーバー（Cloudflare Workers）と全画面表示が要るこのツールは、作成済みの別リポ `onsec` で作るのがよい。

## 1. 要件

| 項目 | 内容 |
|---|---|
| 使う人・場所 | 配信・イベント現場のオペレーター。暗い調整室で、少し離れた所から本番中に見る |
| 必須 | 日本時間の 時:分:秒 を大きく表示／秒の切り替わりが正しい時刻とずれない／同期の状態（誤差・最終同期）が分かる／画面が消えない |
| 目標精度 | 秒の切り替わりが正しい時刻から ±50ミリ秒以内（通常の 4G/5G・Wi-Fi）。実際の誤差は画面に数字で出す |
| 端末 | iPhone 横向き・縦向き、iPad、PC ブラウザ（会場の PC やモニターでも使える） |
| 時刻帯 | 端末の設定に関係なく常に日本時間（Asia/Tokyo）で表示 |
| フロート表示 | デスクトップで、他のソフトの上に常に出る小窓で時計を表示できる（窓の大きさは自由、数字は窓に合わせて伸び縮み） |
| 見た目の変更 | 数字・区切り・補足文字・背景（色または画像）・書体・太さ・注意／未同期の色を自由に変えられる。フロート表示にも同じ見た目で出る |
| オフライン | 同期できないときも表示は止めない。最後の補正値で表示し続け、色と文で知らせる |
| 対象外（今回入れない） | キュー・カウントダウン管理、複数会場の時差表示、アラーム音。必要なら後で相談 |

## 2. 大事な前提の訂正：ブラウザは NTP を直接しゃべれない
- **事実**：NTP は UDP 123番を使う。ブラウザ（PWA）からは UDP を送れないため、Web アプリが NTP サーバーに直接問い合わせることはできない。
- **事実**：Cloudflare Workers も UDP は使えない。Workers の `Date.now()` は「最後の I/O（＝リクエスト到着）の時刻」を返し、処理中は進まない。
  根拠：https://developers.cloudflare.com/workers/reference/security-model/
- **方式**：NTP で合わせてあるサーバーの時計を、HTTPS で何回か問い合わせ、往復時間の半分を補正して端末とのずれを求める（NTP と同じ考え方を HTTP でやる）。
- **未確認**：Cloudflare の Workers 実行サーバー自体の時計精度は公式に数値が出ていない。Cloudflare は NTP サービスを自社運営している（https://developers.cloudflare.com/time-services/ntp/）ので NTP で合わせていると**推測**するが、明記はない。実装後に `time.cloudflare.com` 等との比較で実測して報告する。
- 「本物の NTP（UDP）でないと困る」場合は、下の比較表の Swift ネイティブを選ぶ。

## 3. 技術選定

| | PWA＋Workers（おすすめ） | Swift ネイティブ（iPhone） | Tauri デスクトップ |
|---|---|---|---|
| 時刻の取り方 | HTTPS で往復補正 | 本物の NTP（UDP）を直接 | 本物の NTP（UDP）を直接 |
| 軽さ・配布サイズ | 数十KB。URL を開くだけ | App。TestFlight 配布が要る | 数MB。PC のみ |
| 作りやすさ | 高い | 中（runway でビルド） | 中 |
| 対応端末 | iPhone・iPad・Android・PC 全部 | Apple 端末のみ | Win・Mac のみ |
| 精度の目安 | ±10〜50ミリ秒（回線しだい） | ±10ミリ秒前後 | ±10ミリ秒前後 |
| AI での書きやすさ | 高い | 中 | 中 |

**おすすめ：PWA＋Cloudflare Workers。** 現場では自分の iPhone 以外（会場 PC・iPad・他スタッフの Android）でも同じ URL で出せることが一番効く。秒表示に必要な精度（±50ミリ秒）は HTTPS 補正で足りる。

### バージョン（2026-12-12 に npm で確認した最新安定）
| 物 | バージョン | 根拠 |
|---|---|---|
| Vite | 8.4.2 | https://www.npmjs.com/package/vite |
| React | 19.3.1 | https://www.npmjs.com/package/react |
| TypeScript | 7.0.2 | https://www.npmjs.com/package/typescript |
| Tailwind CSS（＋@tailwindcss/vite） | 4.3.5 | https://www.npmjs.com/package/tailwindcss |
| vite-plugin-pwa | 2.0.0 | https://www.npmjs.com/package/vite-plugin-pwa |
| Hono | 5.0.1 | https://www.npmjs.com/package/hono |
| Wrangler | 4.173.1 | https://www.npmjs.com/package/wrangler |

※ 画面が1枚で部品も少ないため、React と Tailwind CSS は使わず、フレームワークなしの TypeScript と素の CSS で作った（承認時の判断）。
※ テストは Vitest 5.1.2（https://www.npmjs.com/package/vitest）。同梱書体は @fontsource-variable/inter・jetbrains-mono 5.3.1、noto-sans-jp 5.3.2、dseg 0.46.0。
※ 公開・トークン・DNS は `kajisho5/tower` の共通基盤に合わせる（実装時に tower を読む）。

## 4. 時刻合わせの仕組み

```
端末                                    Workers (/api/time)
t0 = performance.now() ─── GET ───────▶  s = Date.now()（リクエスト到着時刻）
t1 = performance.now() ◀── {s} ────────
往復 rtt = t1 - t0
サーバー時刻の推定 = s + rtt/2  （t1 の時点）
```
- 1回の同期で 8回問い合わせ、**往復が一番短い回**だけを採用（混雑の影響を除く）。誤差の上限 = その回の rtt/2。
- 表示時刻 = `performance.timeOrigin + performance.now() + 補正値`。端末の時計（Date.now）は使わない。端末の時計を誰かが変えても表示はぶれない。
- 再同期：60秒ごと、画面に戻ったとき、「いま同期」を押したとき。
- 状態：
  - 同期済み：最終同期 5分以内 かつ 誤差 ±50ミリ秒以下 → 無色
  - 注意：最終同期が5分超、または誤差 ±50ミリ秒超 → 黄（▲＋文）
  - 停止：一度も同期できていない → 赤（■＋文）。端末の時計で表示していると明記
- 秒の切り替わりは requestAnimationFrame で毎フレーム計算し、数字が変わるときだけ描き直す。
- 画面を消さない：Screen Wake Lock API。**未確認**：iPhone のホーム画面に追加した PWA での動作は iOS のバージョンで差があるため、実機（実装後）で確認して報告する。

## 4.5 フロート表示（デスクトップ）

| | ブラウザの小窓機能（おすすめ） | 動画の小窓機能（予備） | Tauri デスクトップアプリ |
|---|---|---|---|
| 仕組み | Document Picture-in-Picture API。本物の HTML をそのまま小窓に出す | 時計を描いた canvas を動画にして、動画の小窓機能で出す | 常に手前に出る専用アプリの窓 |
| 対応 | Chrome・Edge 116以上、Firefox 151以上。**Safari は未対応** | Safari 13.1以上・Chrome 69以上・Firefox 153以上 | Windows・Mac |
| インストール | 不要（同じ URL のまま） | 不要 | 必要（Mac は署名・公証も要る） |
| 制約 | 元のタブを閉じると小窓も閉じる。窓の位置はアプリから指定できない（人がドラッグで動かす） | 同左。文字は画像になるので少しにじむ | なし。起動時に自動で出す・枠なし・半透明などもできる |

根拠：Document PiP の対応ブラウザと制約 https://developer.mozilla.org/en-US/docs/Web/API/Document_Picture-in-Picture_API （対応バージョンは MDN の互換性データ https://github.com/mdn/browser-compat-data の `api/DocumentPictureInPicture.json` で 2026-12-12 に確認）。動画の小窓機能 `HTMLVideoElement.requestPictureInPicture`、`HTMLCanvasElement.captureStream` も同じデータで確認。

**おすすめ：まずブラウザの小窓機能で作り、Safari では動画の小窓機能に切り替える。** 追加のインストールなしで、今の Web アプリにボタン1つ足すだけで済む。
「タブを開いておかずに常駐させたい」「PC起動時に自動で出したい」となったら、そのとき Tauri（最新安定 2.13.0：https://www.npmjs.com/package/@tauri-apps/cli）で同じ画面を包む。今回は作らない。

- 呼び出し：メイン画面右上の「フロート表示」ボタン。小窓機能が使えるブラウザでだけ出す。
- 小窓の中身：時:分:秒 と同期状態の1行のみ。窓が広いときだけ「○○:○○:○○ に同期」も出す。
- 時刻の計算はメイン画面と同じもの（同期処理は1つ）を使う。小窓だけずれることはない。
- **未確認**：動画の小窓機能で、秒の切り替わりが遅れずに出るか（動画のコマ送りの遅れ）。実装後に測って、遅れが 1コマ（約17ミリ秒）を超えるなら Safari では使わない。
- **未確認**：iPhone でも動画の小窓機能で他のアプリの上に時計を出せる可能性がある。実機で確かめるまで約束しない。

見本：`docs/design/float.png`

![フロート表示](design/float.png)

## 4.6 見た目の変更（色・背景・書体）

**変えられるもの**
| 項目 | 内容 |
|---|---|
| プリセット | 標準（暗い地）／白地／7セグ の3つと、自分の設定を残す枠「保存1〜3」 |
| 色 | 数字、区切り（:）、補足の文字、注意、未同期。色の選び方はブラウザ標準の色選び（`<input type="color">`）と16進入力 |
| 背景 | 「色」か「画像」。画像は端末から選び、暗さ（0〜80%）を重ねて数字を読みやすくする |
| 書体 | 同梱：Inter（標準）、JetBrains Mono、Noto Sans JP、DSEG7（7セグ風）。ほかに「この端末の書体」「書体ファイルを読み込む（.ttf/.otf/.woff2）」 |
| 太さ | 書体が持つ範囲で調整 |

**書体の取り込み方と対応**
- 書体ファイルの読み込み：`FontFace` API（Chrome 35・Safari 10・Firefox 41 以上）なので全ブラウザで使える。
- この端末に入っている書体の一覧から選ぶ：Local Font Access API（`queryLocalFonts`）。**Chrome・Edge 103 以上のデスクトップだけ**。Safari・Firefox・スマホでは項目自体を出さない。初回は書体一覧を読む許可をブラウザが聞く。
- 根拠：MDN 互換性データ（https://github.com/mdn/browser-compat-data の `api/FontFace.json`、`api/Window.json` の `queryLocalFonts`、2026-12-12 確認）
- DSEG7 は SIL Open Font License 1.1（npm `dseg` 0.46.0 の license 欄、https://www.npmjs.com/package/dseg）。同梱して配布してよい。ライセンス文を一緒に置く。

**崩れ・読みにくさを防ぐ決まり**
- 数字の幅そろえ：書体によっては数字ごとに幅が違い、秒が変わるたびに全体が左右に揺れる。各桁を「その書体で一番幅の広い数字」の幅の枠に入れて描くので、どの書体でも揺れない。
- 見分けにくい組み合わせの警告：数字の色と背景の明るさの差（コントラスト比）が 4.5 : 1 未満なら、その場で黄色の▲で知らせる。保存は止めない（会場の都合で暗くしたいこともあるため）。背景が画像のときは画像の平均の明るさで計算する。
- 同期の状態の形（○ ▲ ■）は、色を変えても必ず残す。色だけで状態を伝えない。
- 「初期値に戻す」をいつでも押せる。

**保存場所**
- 設定は端末の中（localStorage）に保存。背景画像と読み込んだ書体ファイルはサイズが大きいので IndexedDB に保存。サーバーには送らない。
- 端末ごとの設定になる（別の端末へは引き継がない）。引き継ぎが要るなら、設定の書き出し・読み込みを後で足す。

見本：`docs/design/custom.png`

![見た目の設定](design/custom.png)

## 5. 画面構成
1画面のみ。横向き・縦向きどちらでも数字が画面幅いっぱいになるよう、文字の大きさは画面幅から決める。
- 上：日付・「日本時間」
- 中央：時:分:秒（主役）
- 下：同期の状態1行＋（異常時のみ）「いま同期」ボタン
- デザイン3案は `docs/design/compare.png`（下の6章）

## 6. デザイン3案（正常／異常）
![比較](design/compare.png)

| 案 | 主役 | 正常 → 異常の変わり方 |
|---|---|---|
| A 時計だけ | 時:分:秒 | 下の1行が灰 → 黄の▲＋文＋「いま同期」 |
| B 秒の物差し | その分の何秒目か（0〜60 の物差し）と次の分までの残り秒 | 物差しの線が白の実線 → 赤の点線。下の1行も赤 |
| C 端末とのずれ | 正しい時刻と、この端末の時計のずれ | ずれの棒が白の実線 → 黄の点線。数字の桁を落として表示 |

## 7. 部品分割
| 部品 | 役目 |
|---|---|
| `ClockFace` | 時:分:秒の描画（数字が変わったときだけ更新） |
| `SyncLine` | 同期の状態1行と「いま同期」ボタン |
| `SecondRuler`（B案のみ） | 0〜60秒の物差し |
| `DriftBar`（C案のみ） | 端末とのずれの棒 |
| `useTimeSync` | 同期処理（問い合わせ・最良値選び・状態判定） |
| `useWakeLock` | 画面を消さない |
| `AppearancePanel` | 見た目の設定画面（プリセット・色・背景・書体・太さ、見分けにくさの警告） |
| `useAppearance` | 見た目の設定の読み書き（localStorage／IndexedDB）と画面への反映 |
| `FloatWindow` | 小窓を開く・閉じる、小窓用の時計の描画（Document PiP／動画の小窓機能の切り替え） |

## 8. 状態管理・データ構造
外部の状態管理ライブラリは使わない。

```ts
type SyncState = {
  offsetMs: number | null;   // 正しい時刻 - 端末の単調時計の時刻
  errorMs: number | null;    // 誤差の上限（最良回の rtt/2）
  lastSyncAt: number | null; // 最終同期（performance.now の値）
  status: 'synced' | 'stale' | 'unsynced';
  syncing: boolean;
};
type Appearance = {
  digit: string; separator: string; sub: string; warn: string; stop: string; // 16進の色
  background: { kind: 'color'; color: string } | { kind: 'image'; imageId: string; dim: number };
  font: { kind: 'bundled'; name: 'Inter' | 'JetBrains Mono' | 'Noto Sans JP' | 'DSEG7' }
      | { kind: 'local'; family: string } | { kind: 'file'; fileId: string; family: string };
  weight: number;
};
// /api/time の応答
type TimeResponse = { t: number }; // ミリ秒（UNIX）。キャッシュ禁止ヘッダー付き
```

## 9. フォルダ構成
```
onsec/
├─ web/                 # PWA（Vite）
│  ├─ src/
│  │  ├─ main.ts
│  │  ├─ clock/         # ClockFace, SyncLine, ほか
│  │  ├─ sync/          # timeSync.ts（計算は純関数にしてテストする）
│  │  └─ styles.css
│  └─ public/           # アイコン, manifest
├─ worker/              # Cloudflare Workers + Hono（/api/time と静的配信）
│  └─ src/index.ts
├─ docs/
│  ├─ design.md         # この文書
│  └─ design/           # 見本画像
└─ DESIGN.md            # 見た目の決まり
```

## 10. テスト
- `timeSync` の計算（最良回の選択、誤差、状態判定）を単体テスト。
- Playwright で横向き・縦向きの表示崩れ確認、通信を止めたときの黄・赤表示の確認。
- 実測：公開後に `time.cloudflare.com`（NTP）を基準にした Linux 環境と比べ、ずれを数字で報告。
