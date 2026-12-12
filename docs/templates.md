# テンプレート20個と書体47種（設計案）

状態：実装済み（2026-12-12）。見本は `docs/design/v4/` の3枚。

## 何を足すか
- **テンプレート20個**：1回押すと、色・背景・書体・太さ・背景エフェクトがまとめて変わる（数字の切り替わり方と、粒子の数・省電力など端末に合わせた設定は今のまま）。押したあとに一部だけ変えられる（今の「プリセット」と同じ扱い）。今の3つ（標準・白地・7セグ）は、そのまま20個の中に入れる。
- **書体47種**：今の4種（Inter、JetBrains Mono、Noto Sans JP、7セグ）に43種を足す。種類は「標準・細長い・近未来・等幅・明朝・丸い・ドット/7セグ」の7つに分けて、数字の見本で選ぶ。

## テンプレート一覧（`docs/design/v4/templates.json`）
| # | 名前 | 書体 | エフェクト |
|---|---|---|---|
| 1 | 標準 | Inter | なし |
| 2 | 白地 | Inter | なし |
| 3 | 7セグ 琥珀 | DSEG7 Classic | なし |
| 4 | 7セグ 赤 | DSEG7 Classic | なし |
| 5 | 7セグ 緑 | DSEG7 Modern | なし |
| 6 | ニキシー管 | Big Shoulders Display | 光の玉 |
| 7 | スタジオ | Michroma | 分の放射線（秒に合わせて動く） |
| 8 | 放送卓 | Orbitron | 走査線 |
| 9 | 端末 | VT323 | 走査線 |
| 10 | ピクセル | Press Start 2P | 星空 |
| 11 | 深海 | Manrope | 水面のきらめき |
| 12 | オーロラ | Outfit | オーロラ |
| 13 | 星空 | Sora | 渦巻き |
| 14 | 雪 | Quicksand | 雪 |
| 15 | 紙と墨 | Instrument Serif | なし |
| 16 | 金と緑 | Playfair Display | ゆらぐ光 |
| 17 | ネオン | Unbounded | 粒子の流れ |
| 18 | 高視認 | Anton | なし（黄色地に黒。屋外の日なた用） |
| 19 | 屋外 | Bebas Neue | なし（黒地に白、いちばん太い） |
| 20 | 製図 | IBM Plex Mono | 等高線 |

- 注意（▲）と未同期（■）の色は、テンプレートごとに背景から読める色を決める（例：高視認は黄色地なので濃い茶と濃い赤）。単体テストで20個すべてを確かめる：数字と背景（エフェクトがいちばん明るい所も含む）が 4.5 : 1 以上、注意・未同期と背景が 3 : 1 以上。このテストで「スタジオ」「金と緑」のエフェクトの強さを 0.4 に下げた。

## 書体一覧（`docs/design/v4/fonts.json`）
- 標準：Inter、IBM Plex Sans、Manrope、Space Grotesk、Outfit、Sora、Archivo、Rubik、Roboto Flex、Noto Sans JP
- 細長い：Oswald、Bebas Neue、Anton、Big Shoulders Display、Teko、Saira、Rajdhani
- 近未来：Orbitron、Michroma、Audiowide、Chakra Petch、Exo 2、Unbounded
- 等幅：JetBrains Mono、Space Mono、IBM Plex Mono、Fira Code、Roboto Mono、Red Hat Mono、Share Tech Mono
- 明朝・セリフ：Playfair Display、DM Serif Display、Fraunces、Instrument Serif、Bodoni Moda
- 丸い：M PLUS Rounded 1c、Nunito、Quicksand、Comfortaa
- ドット・7セグ：DSEG7 Classic、DSEG7 Modern、DSEG14 Classic、VT323、Silkscreen、Press Start 2P、DotGothic16、Major Mono Display
- 外したもの：Doto（「:」の形が崩れて時計に向かない）

### 使用許可と入手元（2026-12-12 に npm で確認）
- すべて SIL Open Font License 1.1（無料・アプリへの同梱可）。
- Fontsource の npm パッケージ（`@fontsource/*` 5.3.1、`@fontsource-variable/*` 5.3.1〜5.3.2）と `dseg`（今も使用中）から入れる。https://fontsource.org/ ／ https://github.com/keshikan/DSEG

## 作り方
- 数字と記号だけを表示するので、各書体の「latin」部分（1書体あたり約10〜60KB）だけを使う。
- **選んだときにだけ読み込む**（`FontFace` で読み込み）。起動時に読むのは今の標準書体だけなので、起動の速さは変わらない。
- 一度読んだ書体は端末に保存し、電波がなくても使える（今の書体と同じ保存の仕組み）。
- 明朝の Playfair などは数字の高さがそろわない書体があるので、`font-feature-settings: "lnum", "tnum"` で高さと幅をそろえる。幅は今と同じく1桁ずつ固定の枠に入れる。
- 保存済みの設定（今の4書体・3プリセット）はそのまま読める。

## 設定画面（`docs/design/v4/panel.png`）
- 「見た目」の一番上にテンプレートの一覧（4列×5段、各マスに「29」をその書体と色で表示）。押すとすぐ時計に反映。
- 書体は一覧画面を分け、上の種類ボタンで絞り込む。各行に「17:38:29」の見本と書体名。いちばん下に「自分の書体ファイルを読み込む」（今の機能）。

## 確かめていないこと
- 見本のエフェクトは止めた1コマで、アプリの実際の明るさ（強さの上限あり）より少し明るく見える。
- iPhone 実機で、書体の初回読み込みにかかる時間。
