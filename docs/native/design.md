# onsec を Swift（SwiftUI）で作り直す：設計書

- 日付：2026-12-13
- 状態：案（承認待ち）
- きっかけ：今の iPhone アプリは Web で作った画面をアプリの中で表示している。審査ガイドライン 4.2（最低限の機能）で「Web サイトを包んだだけ」と見られるおそれがあるため、画面ごと iPhone 専用の作りにする。
  https://developer.apple.com/app-store/review/guidelines/#minimum-functionality

## 1. 一行の提案

別のリポジトリにはしない。onsec の `ios/` を作り直す。Web 版（パソコンのブラウザ用、時刻サーバー、紹介ページ）は今のまま残す。

## 2. 要件

- 今の iPhone アプリでできることを、すべて Swift で作り直す。機能は増やさない。
- 見た目は今のまま（承認済みのデザインを変えない）。並べて撮った画面で差がないことを確かめる。
- 時刻の合わせ方は今と同じ（時刻サーバー `https://onsec.kajisho5.workers.dev/api/time` に8回問い合わせ、行き来がいちばん速い1回を使う。誤差は行き来の半分）。
- アプリの中で Web の画面を一切使わない（WKWebView をなくす）。
- 電波なしでも開ける。データは集めない。

### 移す機能（今の Web 版の一覧）

| 分類 | 中身 | 今の場所 |
|---|---|---|
| 時計 | デジタル（24時間・12時間 AM/PM・午前/午後）、時:分:秒、縦画面は 時:分 と 秒 の2段 | web/src/clock/ |
| 時計 | アナログ文字盤12種＋実物風3種、秒針「1秒ごと／なめらか」、未同期は秒針を外す | analogFaces.ts、web/public/faces |
| 時計 | 数字の切り替わり5種（瞬時・クロスフェード・スライド・ロール・ぼかし） | transition.ts |
| 時刻 | 時刻合わせ、誤差、▲（注意）■（未同期）、5分で注意、地域の時刻（端末／日本時間／UTC／ほか） | sync/、timeZone.ts |
| 表示 | ふだんは時計だけ。タップで日付・同期の状態・電池・ボタンを4秒出す | main.ts |
| 表示 | 電池の残量、20%以下で ▲ | battery.ts |
| 表示 | 開いたときは横。ボタンで縦に固定、向きを覚える | orientation.ts（アプリ側は作り済み） |
| 表示 | 画面を消さない、2本指の拡大なし | wakeLock.ts |
| 見た目 | テンプレート20種、自分の設定3つ、保存の確認、初期値に戻す | appearance/ |
| 見た目 | 色5つ、背景（色／画像と暗さ）、見分けやすさの警告 | appearance/ |
| 見た目 | 書体47種（種類で絞り込み）、太さ、端末の書体、書体ファイルの読み込み | fontCatalog.ts |
| 見た目 | 背景エフェクト20種（強さ・速さ・色・粒子の数・正しい秒に合わせる・省電力・小窓にも出す） | effects/ |
| 小窓 | フロート表示（ピクチャ・イン・ピクチャ） | ios/App/ClockPip.swift（作り済み） |
| 言葉 | 日本語／英語（端末の言語） | i18n.ts |
| その他 | プライバシーポリシーとサポートへのリンク | panel.ts |

## 3. 技術

候補の比較（作り直しの土台）：

| 候補 | 軽さ | 配布サイズ | 作りやすさ | 4.2 の心配 | 将来性 | AI での書きやすさ |
|---|---|---|---|---|---|---|
| **Swift＋SwiftUI（おすすめ）** | ◎ | ◎ | ○ | なし | ◎ Apple の本命 | ○ |
| Swift＋UIKit | ◎ | ◎ | △ 画面を組む量が多い | なし | ○ | ○ |
| 今のまま（Web を包む） | ○ | ○ | ◎ | あり | ○ | ◎ |

おすすめは SwiftUI。理由：今の小窓・向き・電池のアプリ側の部品（Swift）をそのまま使え、Web を使わないので 4.2 の心配がなくなる。

| もの | バージョン | 根拠 |
|---|---|---|
| Xcode | 27.2（CI で使っているもの。最新の正式版） | https://developer.apple.com/documentation/xcode-release-notes/xcode-27_2-release-notes |
| Swift | 6.4（Xcode 27 に入っている。言語モードは Swift 6） | 同上、https://developer.apple.com/support/xcode/ |
| 対応 OS | iOS 18.0 以上（今と同じ） | ios/project.yml |
| 外部ライブラリ | 使わない | — |

部品ごとの作り方：

| 部品 | 作り方 |
|---|---|
| 数字 | SwiftUI の Text。桁ごとに分けて、変わった桁だけ切り替わりの動きを付ける |
| アナログ | SwiftUI の Canvas で描く。文字盤の形は Web の定義（SVG の線と点）を Swift に書き写す。実物風3種は今の画像をそのまま使う |
| 背景エフェクト | Metal のシェーダー。面を塗る14種は SwiftUI の `.colorEffect`、粒子6種は `MTKView`（2万粒）で描く。今の GLSL を Metal に書き写す |
| 1秒の刻み | `TimelineView(.animation)`。正しい秒の境目は、時刻合わせのずれを足した時計で決める（今の Web と同じ考え方） |
| 時刻合わせ | URLSession。計算は Web の timeSync.ts と同じ（テストも同じ値で書く） |
| 書体 | 47種の元の TTF/OTF をアプリに入れる（Google Fonts の公式リポジトリと DSEG の配布物から。形式は変えない）。端末の書体は UIFont の一覧、書体ファイルは「ファイル」から選ぶ |
| 背景の画像 | 写真から選ぶ（PhotosPicker）。アプリの中にだけ保存 |
| 設定の保存 | UserDefaults（Codable）。中身の形は Web と同じにする |
| 言葉 | String Catalog（ja・en） |
| 小窓・向き・電池 | 今の ClockPip.swift・OrientationLock.swift を使う。Web とのやりとりの部分は外し、画面から直接呼ぶ |

## 4. 画面と部品

画面は今と同じ2つ：時計の画面と、横から出る「見た目の設定」。

```
OnSecApp
└─ ClockScreen            時計の画面（タップで上下の情報とボタンを出す）
   ├─ EffectBackground    背景（色・画像・エフェクト）
   ├─ DigitalClock        デジタル（横1行／縦2段）
   │   └─ DigitView       1桁と切り替わりの動き
   ├─ AnalogClock         アナログ（Canvas）
   ├─ TopBar              日付・地域・電池・3つのボタン
   ├─ StatusBar           同期の状態（▲■ は常に出す）
   └─ AppearancePanel     見た目の設定（横画面は右、縦画面は下から）
       ├─ TemplateGrid / SlotRow / ConfirmSaveSheet
       ├─ DisplaySection（表示・文字盤・秒針・時刻の表し方・地域）
       ├─ ColorSection / BackgroundSection / EffectSection
       ├─ FontPicker（種類で絞り込み）
       └─ Links（プライバシー・サポート）
```

## 5. 状態とデータ

| もの | 持ち主 | 保存 |
|---|---|---|
| TimeService（ずれ・誤差・最後に合わせた時刻・状態） | アプリ全体で1つ（@Observable） | しない |
| Appearance（色・書体・表示・エフェクトなど） | AppearanceStore（@Observable） | UserDefaults `onsec.appearance.v1`（Web と同じ形の JSON） |
| 保存枠3つ | AppearanceStore | `onsec.slots.v1` |
| 時刻の地域 | ZoneStore | `onsec.timeZone.v1` |
| 向き | OrientationLock（作り済み） | 作り済み |
| 背景の画像・読み込んだ書体 | ファイル（Application Support） | ファイル |

TestFlight で使っている人の設定は WebView の中に保存されていて、Swift 版からは読めない。まだ公開前なので、引き継がない（初めは初期値になる）。

## 6. フォルダ

```
ios/
  project.yml
  App/
    OnSecApp.swift
    Clock/        ClockScreen, DigitalClock, DigitView, AnalogClock, AnalogFaces, TimeFormat
    Time/         TimeService, TimeSync, ZoneStore
    Appearance/   Appearance, Templates, AppearanceStore, Contrast, FontCatalog, FontRegistry
    Panel/        AppearancePanel と各 Section
    Effects/      EffectCatalog, EffectBackground, Shaders.metal, Particles.metal
    System/       ClockPip, OrientationLock, Battery, Haptics なし
    Resources/    Fonts/, Faces/, Localizable.xcstrings, Assets.xcassets
  Tests/          TimeSyncTests, TimeFormatTests, ContrastTests, TemplatesTests
```

`Web/` フォルダ、`ClockWebView.swift`、`BundledWebHandler.swift` は消す。

## 7. 進め方

1回で全部を差し替えず、3回に分けて TestFlight に出す。各回で Web 版と並べた画面写真を撮って差を確かめる。

1. **時計の土台**：時刻合わせ、デジタル、切り替わり5種、タップで出る情報、電池、向き、小窓、テンプレート20種、色、書体47種、保存枠、言葉
2. **アナログ**：文字盤15種、秒針
3. **背景**：画像、エフェクト20種（Metal）、見分けやすさの警告

3が終わった時点で、今の Web 版の iPhone アプリと同じことができる。そこで App Store に出し直す。

## 8. 審査中の 1.0 の扱い（おすすめ）

今の審査は止めない。通ったら、その 1.0 は公開せずに待つ（公開は手動にしてある）。Swift 版を 1.0 のビルドとして差し替えて出し直すか、1.0 を公開して Swift 版を 1.1 にするかは、そのときに選ぶ。却下された場合は、Swift 版で出し直す。

## 9. 確かめ方と、確かめられないこと

- この作業場には Swift がない。組み立てと自動テストは GitHub の Mac（runway の仕組み）で行う。
- 画面の確認は GitHub 上のシミュレーターで撮る。ただしこのシミュレーターは遅くて止まることがあり、これまでも何度か撮れなかった。撮れなかったときは、TestFlight で実機を見てもらうことになる。
- 背景エフェクトの重さ（2万粒）と電池の減りは、実機でしか分からない。

## 10. やらないこと

- 機能を増やさない（ウィジェット、Apple Watch、通知なども入れない）。
- Web 版は直さない（パソコン用として残す）。
