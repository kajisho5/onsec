# onsec

現場オペレーター向けの、ネットで合わせた正確な日本時間の時計です。秒の切り替わりまで合わせて大きく表示します。

- 時刻サーバー（Cloudflare Workers）に何回か問い合わせ、行き来にかかった時間を差し引いて合わせます。誤差は画面の下に数字で出ます
- 同期が止まったり回線が遅かったりすると、黄色の ▲、合わせられないと赤の ■ で知らせます
- 「フロート表示」で、他のソフトの上に常に出る小窓にできます（Chrome・Edge・Firefox。Safari は動画の小窓機能で代わりに出します）
- 「見た目」で色・背景（色／画像）・書体・太さを変えられます。設定は端末の中だけに保存します
- ホーム画面に追加すると、アプリのように全画面で使えます。表示中は画面が消えないようにします（対応ブラウザのみ）

## 開発

```sh
npm ci
npm test          # 単体テスト
npm run build     # 型チェックとビルド（dist/ に出力）
npx wrangler dev  # http://localhost:8787 で画面と /api/time を確認
```

設計は [docs/design.md](docs/design.md)、見た目の決まりは [DESIGN.md](DESIGN.md) にあります。

## 公開

main に反映されると GitHub Actions が Cloudflare Workers へ公開します（鍵は [kajisho5/tower](https://github.com/kajisho5/tower) が入れます）。

## ライセンス

同梱の書体（47種）はすべて SIL Open Font License 1.1 です（DSEG は `web/public/licenses/DSEG-LICENSE.txt`、ほかは `web/public/licenses/fonts-OFL.txt`）。

## iPhone アプリ（TestFlight）

`ios/` は、公開中の Web 版（https://onsec.seventh-well.com）を全画面で開く iPhone アプリです。時計の中身はすべて Web 側にあり、アプリは「画面を消さない」「状態バーとホームバーを隠す」「開けないときの案内」だけを足します。

- Bundle ID：`com.seventhwell.onsec`
- 確認（テスト、コンパイル、画面写真）：`.github/workflows/ios-sim.yml`。折りたたみの画面は App Store に出す前に `.github/workflows/ios-duo.yml` を手で動かす
- TestFlight へ送る：Actions の「testflight」を手動で動かすか、`v` で始まるタグを push する（kajisho5/runway の共通ワークフロー）
