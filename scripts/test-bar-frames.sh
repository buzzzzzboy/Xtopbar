#!/usr/bin/env bash
# 工作列排版的数字基准：用固定的示范 App 和几份固定设定排一次，每个元件的位置、大小都要和基准相同。
# 用独立的设定域（--defaults-suite），不碰使用者真正的设定；不画出工作列，也不注册快捷键。
#
#   ./scripts/test-bar-frames.sh                  —— 比对（要先跑过 ./build.sh）
#   ./scripts/test-bar-frames.sh --record [案例…] —— 重录基准。只有刻意改了排版才用
set -uo pipefail
cd "$(dirname "$0")/.."
BIN="Xtopbar.app/Contents/MacOS/Xtopbar"
DIR="scripts/tests/bar-frames"
OUT="build/bar-frames"

[ -x "$BIN" ] || { echo "✗ 找不到 $BIN，先跑 ./build.sh"; exit 1; }
# 旧的执行档不认得这个参数会直接开起整个 App，先挡下来
grep -aq -- "--dump-bar-frames" "$BIN" || { echo "✗ 执行档不支援 --dump-bar-frames，先跑 ./build.sh"; exit 1; }

RECORD=0
[ "${1:-}" = "--record" ] && { RECORD=1; shift; }
mkdir -p "$OUT"

# 每个案例排两次：一开始就用这套长相 / 执行中从别套换过来（$2 = -switched）。两次都要和基准相同
run_case() {
  local name="$1$2" suite="xtopbar.frames.$1$2" switch=""
  [ -n "$2" ] && switch="--from-other-look"
  defaults delete "$suite" >/dev/null 2>&1
  defaults import "$suite" "$DIR/$1.plist" || return 1
  # 时钟的宽跟系统语言和时制走，固定下来，换一台 Mac 跑也一样
  # 正常一两秒就结束；卡住的话 20 秒后收掉
  perl -e 'alarm 20; exec @ARGV' "$BIN" --defaults-suite "$suite" --dump-bar-frames "$OUT/$name.json" $switch \
    -AppleLocale zh_TW -AppleLanguages "(zh-Hant-TW)" -AppleICUForce24HourTime YES \
    >"$OUT/$name.log" 2>&1
  local status=$?
  # delete 只清内容，会留下一个空的 plist，一起拿掉
  defaults delete "$suite" >/dev/null 2>&1
  rm -f "$HOME/Library/Preferences/$suite.plist"
  return $status
}

if [ "$#" -gt 0 ]; then cases=("$@"); else
  cases=(); for f in "$DIR"/*.plist; do cases+=("$(basename "$f" .plist)"); done
fi

# 各案例互不相干，同时跑
failed=0
for variant in "" "-switched"; do
  pids=()
  for name in "${cases[@]}"; do rm -f "$OUT/$name$variant.json"; run_case "$name" "$variant" & pids+=($!); done
  for i in "${!cases[@]}"; do
    base="${cases[$i]}"; name="$base$variant"
    if ! wait "${pids[$i]}" || [ ! -s "$OUT/$name.json" ]; then
      echo "FAIL $name：没有产出数字"; tail -5 "$OUT/$name.log"; failed=1
    elif [ "$RECORD" = "1" ] && [ -z "$variant" ]; then
      cp "$OUT/$name.json" "$DIR/$name.json"; echo "recorded $name"
    elif diff -u "$DIR/$base.json" "$OUT/$name.json" >"$OUT/$name.diff"; then
      echo "ok $name"
    else
      echo "FAIL $name"; head -40 "$OUT/$name.diff"; failed=1
    fi
  done
done
[ "$failed" = "0" ] && echo "ALL OK"
exit "$failed"
