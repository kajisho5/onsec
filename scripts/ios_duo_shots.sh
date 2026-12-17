#!/bin/bash
# iPhone Duo（折りたたみ）のシミュレーターでアプリを開き、画面写真を撮る（.github/workflows/ios-duo.yml から呼ぶ）。
# 調べるための道具で、App Store 用の画面写真は撮らない。シミュレーターの姿勢（開く・閉じる）を変える命令が
# 分からないうちは、命令の一覧も記録に残す。
# 使い方：ios_duo_shots.sh <OnSec.app> <出力先>
set -euo pipefail
app="$1"; out="$2"
root="$(cd "$(dirname "$0")/.." && pwd)"
bundle_id="com.seventhwell.onsec"
mkdir -p "$out/logs" "$out/shots"
out="$(cd "$out" && pwd)"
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

step "シミュレーターの命令と端末の一覧を記録する"
{
  xcodebuild -version; xcodebuild -showsdks | grep -i ios || true
  echo "== devicetypes"; xcrun simctl list devicetypes | grep -iE "duo|fold" || echo "（Duo の端末の種類がありません）"
  echo "== devices"; xcrun simctl list devices available | grep -iE "duo|fold|^--" || true
  echo "== simctl help"; xcrun simctl help 2>&1 || true
  for sub in ui io; do echo "== simctl help $sub"; xcrun simctl help "$sub" 2>&1 || true; done
  # 姿勢（開く・閉じる）を変える道具を探す。simctl には見当たらなかった（2026-12-14）
  echo "== Xcode の道具"; ls "$(xcode-select -p)/usr/bin" | tr '\n' ' '; echo
  echo "== devicectl"; xcrun devicectl help 2>&1 | head -60 || true
  echo "== devicetype"; python3 - <<'PY' || true
import json, subprocess, pathlib, plistlib
t = [x for x in json.loads(subprocess.run(["xcrun", "simctl", "list", "devicetypes", "-j"], capture_output=True, text=True).stdout)["devicetypes"] if "Duo" in x["name"]]
for x in t:
    print(json.dumps(x, indent=1))
    for f in pathlib.Path(x.get("bundlePath", "")).rglob("*.plist"):
        print("--", f)
        try: print(json.dumps(plistlib.loads(f.read_bytes()), indent=1, default=str)[:6000])
        except Exception as e: print("読めません", e)
PY
} > "$out/logs/tools.txt" 2>&1
grep -iE "duo|fold|pose|posture|hinge" "$out/logs/tools.txt" || echo "Duo・姿勢に関する行が見つかりません"

dev="$(xcrun simctl list devices available -j | python3 -c "import json,sys; d=json.load(sys.stdin)['devices']; c=[x for r,l in sorted(d.items(), reverse=True) if 'iOS' in r for x in l if 'duo' in x['name'].lower()]; print(c[0]['udid'] if c else '')")"
[ -n "$dev" ] || { echo "iPhone Duo のシミュレーターがありません"; xcrun simctl list devices available; exit 1; }
xcrun simctl list devices available | grep "$dev"

xcrun simctl boot "$dev" 2>/dev/null || true
step "起動待ち"; lim 480 xcrun simctl bootstatus "$dev" -b >/dev/null
step "アプリを入れる"; lim 480 xcrun simctl install "$dev" "$app"

# 画面の番号を調べる。画面を指定しないで撮ると、番号の一覧を出して失敗する（2026-12-14 の実行：
#   --display=3  LCD-1 (primary-1) 2007x2853 ／ --display=1  LCD (primary) 1398x2034）
probe="$(xcrun simctl io "$dev" screenshot "$out/logs/probe.png" 2>&1 || true)"
echo "$probe"
# 外側は LCD (primary)、内側は LCD-1 (primary-1)
outer="$(echo "$probe" | sed -n 's/.*--display=\([0-9]*\)  *LCD (primary).*/\1/p')"
inner="$(echo "$probe" | sed -n 's/.*--display=\([0-9]*\)  *LCD-1 .*/\1/p')"
[ -n "$outer" ] && [ -n "$inner" ] || { echo "外側と内側の画面の番号が分かりません"; exit 1; }
step "画面の番号: 外側 ${outer}、内側 ${inner}"

shot() { # 名前 向き 見た目
  local name="$1" orient="$2" look="$3" json log t=0
  log="$out/logs/$name.log"
  json="$(python3 -c "import json,sys,base64; print(base64.b64encode(json.dumps(json.load(open(sys.argv[1]))[sys.argv[2]]).encode()).decode())" "$root/ios/screenshots/appearances.json" "$look")"
  for try in 1 2 3; do
    step "起動 ${name}（${try}回目）"
    if lim 90 xcrun simctl launch --terminate-running-process --stderr="$log" "$dev" "$bundle_id" -onsec.orientation "$orient" -onsecAppearance "$json" >/dev/null; then break; fi
    [ "$try" -lt 3 ] || { echo "$name: 起動できませんでした"; return 1; }
    sleep 15
  done
  until grep -q 'onsec-debug state' "$log" 2>/dev/null; do
    [ "$t" -ge 90 ] && { echo "$name: 画面が 90 秒で開きませんでした"; return 1; }
    sleep 1; t=$((t + 1))
  done
  sleep 2
  # 点いている画面だけを撮る。消えている画面を撮ると 1 枚に 3 分かかった（2026-12-14 の実行）
  lim 180 xcrun simctl io "$dev" screenshot --display="$display" "$out/shots/$name.png" 2>&1 | grep -v 'Detected file type' || true
  grep 'onsec-debug state' "$log" | tail -1
  if grep -E 'onsec-debug (error|rejection)' "$log"; then echo "$name: 画面の中でエラー"; return 1; fi
}

# 閉じた状態（起動したときの姿勢）。外側の画面に出る
display="$outer"
shot closed-01-landscape-standard landscape standard
shot closed-02-portrait-studio-timecode portrait studio-timecode

# 開いた状態にする。simctl には姿勢を変える命令がないので、devicehubctl（MIT、1 ファイルの Swift。中身を読んで確かめた版に固定）の
# hinge を使う。シミュレーターの中で SpringBoard の試験用の窓口を呼ぶ仕組みで、Apple が公開していない窓口なので Xcode が変わると動かなくなりうる
step "devicehubctl を用意する"
tool="$(mktemp -d)/devicehubctl"
git clone -q https://github.com/ChrisThoma/devicehubctl.git "$tool"
git -C "$tool" checkout -q 698df0560293cdb16023b2e3d8a0039d6d347e31
( cd "$tool" && lim 600 swift build -c release 2>&1 | tail -3 )
step "開く（180 度）"
lim 120 "$tool/.build/release/devicehubctl" "$dev" hinge 180
sleep 6
display="$inner"
# 1 枚に 3 分あまりかかるので、枚数をしぼる（2026-12-17 の実行は 11 枚で 45 分の上限を超えた）
shot open-01-landscape-standard landscape standard

# 半分だけ開いた状態（100 度）。折り目が画面を2つに分けるので、時計が折り目にかからないかを見る
step "半分だけ開く（100 度）"
lim 120 "$tool/.build/release/devicehubctl" "$dev" hinge 100
sleep 6
shot half-01-landscape-standard landscape standard
shot half-02-landscape-studio-ring landscape studio-ring
shot half-03-landscape-analog landscape analog

# 持ち方を変えて、机に立てる向き（折り目が横に走り、面が上下に並ぶ）にする。
# rotate は DeviceHub の窓のボタンを押す仕組みなので、窓のない機械では動かないことがある。動かなければ、撮れなかったと記録して終わる
step "持ち方を変える（90 度回す）"
# 窓がないと rotate は「DeviceHub isn't running」で断る（2026-12-17 の実行）。先に窓を開けておく
open -a DeviceHub || echo "DeviceHub を開けませんでした"
sleep 30
if lim 120 "$tool/.build/release/devicehubctl" "$dev" rotate; then
  lim 60 "$tool/.build/release/devicehubctl" "$dev" state || echo "state を読めませんでした"
  sleep 6
  shot tabletop-01-standard landscape standard
  shot tabletop-02-analog landscape analog
else
  echo "TABLETOP-NOT-TAKEN: シミュレーターを回せませんでした。机に立てる向きは撮れていません"
fi
python3 - "$out/shots" <<'PY'
import struct, sys, pathlib
for p in sorted(pathlib.Path(sys.argv[1]).glob("*.png")):
    w, h = struct.unpack(">II", p.read_bytes()[16:24])
    print(p.name, f"{w}x{h}")
PY
