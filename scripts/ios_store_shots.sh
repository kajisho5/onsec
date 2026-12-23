#!/bin/bash
# App Store の画像に使う画面写真（iPhone は縦、iPad は横）を、シミュレーターで撮る（.github/workflows/store-shots.yml から呼ぶ）。
# 数字の切り替わりの途中を撮らないよう、切り替えの動きは止める。時刻は日本時間にそろえる。
# 使い方：ios_store_shots.sh <iphone|ipad> <OnSec.app> <出力先>
set -euo pipefail
kind="$1"; app="$2"; out="$3"
root="$(cd "$(dirname "$0")/.." && pwd)"
bundle_id="com.seventhwell.onsec"
mkdir -p "$out/logs" "$out/shots"; out="$(cd "$out" && pwd)"
step() { echo "[$(date +%T)] $*"; }
lim() { # 秒 コマンド...。返ってこない命令で全体が止まらないようにする
  local secs="$1" rc=0; shift
  "$@" & local pid=$!
  ( sleep "$secs"; kill -TERM "$pid" 2>/dev/null && echo "時間切れ（${secs}秒）: $*" >&2 ) >/dev/null & local w=$!
  disown "$w" 2>/dev/null || true
  wait "$pid" || rc=$?
  kill "$w" 2>/dev/null || true
  return "$rc"
}
case "$kind" in iphone) want='iPhone .*Pro Max' ;; ipad) want='iPad Pro .*13' ;; *) echo "iphone か ipad"; exit 2 ;; esac
dev="$(xcrun simctl list devices available -j | python3 -c "import json,sys,re; d=json.load(sys.stdin)['devices']; c=[x for r,l in sorted(d.items(), reverse=True) if 'iOS' in r for x in l if re.search(sys.argv[1], x['name'])]; print(c[0]['udid'] if c else '')" "$want")"
[ -n "$dev" ] || { echo "シミュレーターがありません"; exit 1; }
xcrun simctl boot "$dev" 2>/dev/null || true
step "起動待ち"; lim 480 xcrun simctl bootstatus "$dev" -b >/dev/null
step "アプリを入れる"; lim 480 xcrun simctl install "$dev" "$app"

# iPad は横向きで撮る（iPad は横で使うのがふつうのため）。端末を回すので、UI テストの仕組みを使う
if [ "$kind" = ipad ]; then
  HIDE_NOTES=YES "$root/ios/screenshots/ui_tests.sh" wide "$dev" "$(dirname "$app")/.." "$out/shots" \
    high-vis:high-vis:: standard:standard:: aurora:aurora:: analog-steel:analog-steel:: neon:neon:: dual:face-dual:: \
    stopwatch-ja:standard:store:ja stopwatch-en:standard:store:en \
    chrome-ja:standard:chrome:ja chrome-en:standard:chrome:en 2>&1 | tee "$out/logs/ipad.log"
  ls -la "$out/shots"
  exit 0
fi

# 「名前:見た目:言葉」。ストップウォッチと操作の行（chrome）は画面に文字が出るので、日本語と英語で撮る
for item in high-vis:high-vis: standard:standard: aurora:aurora: analog-steel:analog-steel: neon:neon: dual:face-dual: stopwatch-ja:standard:ja stopwatch-en:standard:en chrome-ja:standard:ja chrome-en:standard:en; do
  IFS=: read -r name look lang <<<"$item"
  extra=(); [ -z "$lang" ] || extra=(-onsecStopwatchDemo store -AppleLanguages "($lang)")
  case "$name" in chrome-*) extra=(-onsecOpen chrome -AppleLanguages "($lang)") ;; esac
  log="$out/logs/$name.log"; t=0
  json="$(python3 -c "import json,sys,base64; a=json.load(open(sys.argv[1]))[sys.argv[2]]; a['transition']='instant'; print(base64.b64encode(json.dumps(a).encode()).decode())" "$root/ios/screenshots/appearances.json" "$look")"
  for try in 1 2 3; do
    step "起動 ${name}（${try}回目）"
    if lim 90 xcrun simctl launch --terminate-running-process --stderr="$log" "$dev" "$bundle_id" \
      -onsec.orientation portrait -onsec.timeZone.v1 Asia/Tokyo -onsecHideNotes YES -onsecAppearance "$json" ${extra[@]+"${extra[@]}"} >/dev/null; then break; fi
    [ "$try" -lt 3 ] || { echo "$name: 起動できませんでした"; exit 1; }
    sleep 15
  done
  until grep -q 'onsec-debug state' "$log" 2>/dev/null; do
    [ "$t" -ge 90 ] && { echo "$name: 画面が 90 秒で開きませんでした"; exit 1; }
    sleep 1; t=$((t + 1))
  done
  sleep 2
  lim 240 xcrun simctl io "$dev" screenshot "$out/shots/$name.png"
  grep 'onsec-debug state' "$log" | tail -1 | grep -q '"synced":true' || { echo "$name: 時刻サーバーと同期できていません"; exit 1; }
  if grep -E 'onsec-debug (error|rejection)' "$log"; then echo "$name: 画面の中でエラー"; exit 1; fi
done
ls -la "$out/shots"
