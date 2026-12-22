#!/bin/bash
# シミュレーターでアプリを開き、画面の状態を記録して画面写真を撮る（.github/workflows/ios-sim.yml から呼ぶ）
# 使い方：run.sh <OnSec.app> <出力先>
set -euo pipefail
app="$1"; out="$2"
here="$(cd "$(dirname "$0")" && pwd)"
bundle_id="com.seventhwell.onsec"

# 1つの操作に時間の上限を付ける。シミュレーターの操作が返ってこないと、記録が残らないまま全体が打ち切られるため
# 画面写真の上限。CI の macOS ランナーでは、背景エフェクトが動いている画面の撮影に1分を超えることがある（2026-12-12 の実行で 60 秒を超えて失敗）
SHOT_LIMIT=180

lim() { # 秒 コマンド...
  local secs="$1" rc=0; shift
  "$@" & local pid=$!
  ( sleep "$secs"; kill -TERM "$pid" 2>/dev/null && echo "時間切れ（${secs}秒）: $*" >&2 ) >/dev/null & local w=$!
  # 見張り役を止めたときの「Terminated」の表示を出さない
  disown "$w" 2>/dev/null || true
  wait "$pid" || rc=$?
  kill "$w" 2>/dev/null || true
  [ "$rc" -eq 0 ] || step "失敗（終了コード ${rc}）: $*"
  return "$rc"
}
step() { echo "[$(date +%T)] $*"; }
mkdir -p "$out/logs" "$out/shots" "$out/crash"
# 記録の書き出し先（simctl launch --stderr）は絶対パスで渡す（相対パスだと、起動が「No such process」で失敗する疑いがあるため）
out="$(cd "$out" && pwd)"
# 途中で止まったら、アプリが落ちた記録を残す
trap 'cp ~/Library/Logs/DiagnosticReports/OnSec* "$out/crash/" 2>/dev/null || true' EXIT

# 使える端末から、iPhone の Pro Max（6.9 インチ）と iPad Pro 13 インチを選ぶ
devices_json="$(xcrun simctl list devices available -j)"
pick() { python3 -c "import json,sys,re; d=json.load(sys.stdin)['devices']; c=[x for r,l in sorted(d.items(), reverse=True) if 'iOS' in r for x in l if re.search(sys.argv[1], x['name'])]; print(c[0]['udid'] if c else '')" "$1" <<<"$devices_json"; }
iphone="$(pick 'iPhone .*Pro Max')"
ipad="$(pick 'iPad Pro .*13')"
[ -n "$iphone" ] && [ -n "$ipad" ] || { echo "使えるシミュレーターが見つかりません"; xcrun simctl list devices available; exit 1; }
xcrun simctl list devices available | grep -E "$iphone|$ipad"

# 立ち上げとアプリを入れるのは、混んだ GitHub の機械では 1 回 3 分を超えることがある（2026-12-12 に iPad で 3 分超え）ので、上限は 8 分にする
boot() { xcrun simctl boot "$1" 2>/dev/null || true; step "起動待ち $1"; lim 480 xcrun simctl bootstatus "$1" -b >/dev/null; step "アプリを入れる $1"; lim 480 xcrun simctl install "$1" "$app"; }
# 端末は 1 台ずつ動かす。混んだ GitHub の機械で 2 台を同時に起こしておくと、後から使う iPad が
# 命令に答えなくなり、起動が 3 回とも時間切れになった（2026-12-14 に 2 回続けて）
# 状態バーの時刻などもそろえる
start_device() { boot "$1"; lim 60 xcrun simctl status_bar "$1" override --time "9:41" --batteryState charged --batteryLevel 100 || true; }
start_device "$iphone"

# 時刻は日本時間にそろえる（シミュレーターは UTC なので、2 つの地域の文字盤が同じ時刻になってしまうため）
run_app() { # 端末 ログ名 向き 見た目 [ストップウォッチの状態 running / stopped、または開いておく所 chrome / looks / shape / font など]
  local dev="$1" name="$2" orient="$3" look="$4" watch="${5:-}"
  local json
  json="$(python3 -c "import json,sys,base64; print(base64.b64encode(json.dumps(json.load(open(sys.argv[1]))[sys.argv[2]]).encode()).decode())" "$here/appearances.json" "$look")"
  local extra=()
  case "$watch" in
    "") ;;
    running|stopped) extra=(-onsecStopwatchDemo "$watch") ;;
    *) extra=(-onsecOpen "$watch") ;;
  esac
  # 空の配列を macOS の古い bash（3.2）でも扱えるように書く
  launch "$dev" "$out/logs/$name.log" -onsec.orientation "$orient" -onsec.timeZone.v1 Asia/Tokyo -onsecAppearance "$json" ${extra[@]+"${extra[@]}"}
}

# 起動。起きたばかりの端末は起動を受け付けないことがあるので、3回まで間をあけてやり直す。
# 3回とも駄目なら、端末側の記録（起動を受け持つ部分）を残して止める
launch() { # 端末 ログ 起動引数...
  local dev="$1" log="$2"; shift 2
  for try in 1 2 3; do
    lim 30 xcrun simctl terminate "$dev" "$bundle_id" 2>/dev/null || true
    step "起動 ${log##*/}（${try}回目）"
    if lim 90 xcrun simctl launch --terminate-running-process --stderr="$log" "$dev" "$bundle_id" "$@" >/dev/null; then return 0; fi
    echo "起動に失敗（${try}回目）。待ってやり直します"
    sleep 15
  done
  lim 30 xcrun simctl listapps "$dev" | grep -A3 "$bundle_id" || echo "アプリが入っていません"
  lim 120 xcrun simctl spawn "$dev" log show --last 3m --style compact \
    --predicate 'process == "runningboardd" OR process == "SpringBoard" OR process == "launchd_sim" OR process == "OnSec"' \
    | grep -iE 'onsec|error|fail|deny' | tail -80 || true
  return 1
}

# 画面が開くまで待つ。画面は開いた 4 秒後に状態を記録する（DebugHarness）ので、その記録が出るまで最大 secs 秒待つ。
# 起きたばかりのシミュレーターは開くのに 20 秒近くかかることがあり、決まった秒数だけ待つと読み込み中の画面を撮ってしまうため
wait_ready() { # ログ 秒
  local log="$1" secs="$2" t=0
  until grep -q 'onsec-debug state' "$log" 2>/dev/null; do
    [ "$t" -ge "$secs" ] && { step "画面が ${secs} 秒で開きませんでした: ${log##*/}"; return 1; }
    sleep 1; t=$((t + 1))
  done
  step "画面が開いた（${t} 秒）: ${log##*/}"
}

step "1) 動作確認"
# 1) 動作確認：初期の見た目で 15 秒動かし、画面の中の状態とエラーを見る
run_app "$iphone" smoke landscape standard
wait_ready "$out/logs/smoke.log" 90 || true
sleep 8
lim "$SHOT_LIMIT" xcrun simctl io "$iphone" screenshot "$out/logs/smoke.png"
cat "$out/logs/smoke.log" || true
grep -q 'onsec-debug state' "$out/logs/smoke.log" || { echo "画面の状態が記録されていません（画面が開いていない可能性）"; exit 1; }
if grep -E 'onsec-debug (error|rejection|csp|console.error)' "$out/logs/smoke.log"; then echo "画面の中でエラーが出ています"; exit 1; fi
grep 'onsec-debug state' "$out/logs/smoke.log" | tail -1 | grep -q '"synced":true' || { echo "時刻サーバーと同期できていません"; exit 1; }

# 2) 画面写真（shots.txt のうち、その端末のぶんだけを撮る）
shots() { # 種類（iphone / ipad） 端末
grep -v '^#' "$here/shots.txt" | while read -r kind name orient look watch; do
  [ "$kind" = "$1" ] || continue
  dev="$2"
  run_app "$dev" "$kind-$name" "$orient" "$look" "$watch"
  wait_ready "$out/logs/$kind-$name.log" 90 || { echo "$kind $name: 画面が開きませんでした"; exit 1; }
  sleep 2
  mkdir -p "$out/shots/$kind"
  raw="$out/shots/$kind/$name.raw.png"
  lim "$SHOT_LIMIT" xcrun simctl io "$dev" screenshot "$raw"
  if grep -E 'onsec-debug (error|rejection|csp|console.error)' "$out/logs/$kind-$name.log"; then echo "$kind $name: 画面の中でエラー"; exit 1; fi
  # 横向きで撮った画像は縦の向きのまま保存されるので、横に直す
  python3 "$here/orient.py" "$raw" "$out/shots/$kind/$name.png" "$orient"
  rm -f "$raw"
done
}
step "2) 画面写真（iPhone）"
shots iphone "$iphone"

step "3) フロート表示"
# 3) フロート表示：開いてから、アプリを裏に回し（設定アプリを開く）、小窓の時計が進み続けるかを見る。
#    シミュレーターが小窓に対応していないこともあるので、ここでは失敗にせず記録だけ残す（結果は人が見る）
launch "$iphone" "$out/logs/float.log" -onsec.orientation landscape -onsecFloatTest YES || true
wait_ready "$out/logs/float.log" 90 || true
sleep 10
lim "$SHOT_LIMIT" xcrun simctl io "$iphone" screenshot "$out/logs/float-open.png"
lim 60 xcrun simctl launch "$iphone" com.apple.Preferences >/dev/null || true
sleep 10
lim "$SHOT_LIMIT" xcrun simctl io "$iphone" screenshot "$out/logs/float-bg-1.png"
sleep 3
lim "$SHOT_LIMIT" xcrun simctl io "$iphone" screenshot "$out/logs/float-bg-2.png"
sleep 20
lim "$SHOT_LIMIT" xcrun simctl io "$iphone" screenshot "$out/logs/float-bg-3.png"
grep -E 'onsec-(pip|debug float)' "$out/logs/float.log" || echo "小窓の記録がありません"

step "左右に払う切り替え（iPhone）"
"$here/ui_tests.sh" swipe "$iphone" "$(dirname "$app")/.."

step "4) 画面写真（iPad）"
# iPhone を止めてから iPad を起こす
lim 120 xcrun simctl shutdown "$iphone" || true
start_device "$ipad"
shots ipad "$ipad"
step "5) 画面写真（iPad の横向き）"
"$here/ui_tests.sh" wide "$ipad" "$(dirname "$app")/.." "$out/shots/ipad" \
  10-wide-standard:standard:: 11-wide-stopwatch:standard:running:ja 12-wide-stopwatch-stopped:high-vis:stopped:ja 13-wide-stopwatch-steel:analog-steel:running:en
ls -la "$out/shots"/*
