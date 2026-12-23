#!/bin/bash
# UI テスト（ios/UITests）を、起動済みのシミュレーターで動かす。先に xcodebuild build-for-testing をしておく。
# 使い方：ui_tests.sh swipe <端末> <Products の場所>
#         [HIDE_NOTES=YES] ui_tests.sh wide <端末> <Products の場所> <出力先> <名前:見た目:ストップウォッチの状態か chrome（操作の行を出す）:言葉>...（空でよい所は空にする）
set -euo pipefail
mode="$1"; dev="$2"; products="$3"; shift 3
here="$(cd "$(dirname "$0")" && pwd)"
run="$(find "$products" -maxdepth 1 -name '*.xctestrun' | head -1)"
[ -n "$run" ] || { echo "xctestrun がありません（build-for-testing をしていない）"; exit 1; }
case "$mode" in
  swipe) test=testSwipeBetweenClockAndStopwatch ;;
  wide)
    test=testWideShots
    out="$1"; shift; mkdir -p "$out"; out="$(cd "$out" && pwd)"
    plan="$(mktemp)"
    # 数字の切り替わりの途中を撮らないよう、切り替えの動きは止める。時刻は日本時間にそろえる
    python3 - "$here/appearances.json" "$@" > "$plan" <<'PY'
import base64, json, os, sys
looks = json.load(open(sys.argv[1])); plan = []
for item in sys.argv[2:]:
    name, look, watch, lang = item.split(":")
    a = dict(looks[look], transition="instant")
    args = ["-onsec.timeZone.v1", "Asia/Tokyo", "-onsecHideNotes", os.environ.get("HIDE_NOTES", "NO"), "-onsecAppearance", base64.b64encode(json.dumps(a).encode()).decode()]
    if watch == "chrome": args += ["-onsecOpen", watch]
    elif watch: args += ["-onsecStopwatchDemo", watch]
    if lang: args += ["-AppleLanguages", f"({lang})"]
    plan.append({"name": name, "args": args})
print(json.dumps(plan))
PY
    # TEST_RUNNER_ を付けた変数は、付けない名前でテストの中に渡る（xcodebuild の決まり）
    export TEST_RUNNER_ONSEC_PLAN="$plan" TEST_RUNNER_ONSEC_OUT="$out" ;;
  *) echo "swipe か wide"; exit 2 ;;
esac
xcodebuild test-without-building -xctestrun "$run" -destination "id=$dev" \
  -only-testing:"OnSecUITests/ScreenTests/$test" -parallel-testing-enabled NO -test-timeouts-enabled YES -maximum-test-execution-time-allowance 900
