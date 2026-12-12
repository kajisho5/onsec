#!/bin/bash
# 時計の画面（Web）をビルドして、アプリに同梱する ios/Web へコピーする。CI（ios-build・TestFlight）が xcodegen の前に動かす。
set -euo pipefail
cd "$(dirname "$0")/.."
npm ci --no-audit --no-fund
npm run build
rm -rf ios/Web
cp -R dist ios/Web
# アプリの中では使わないもの：端末への保存の仕組み（Service Worker）と、Web サーバー用の設定
rm -f ios/Web/sw.js ios/Web/workbox-*.js ios/Web/_headers
test -f ios/Web/index.html
echo "ios/Web: $(find ios/Web -type f | wc -l | tr -d ' ') files"
