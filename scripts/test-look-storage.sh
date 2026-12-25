#!/usr/bin/env bash
# 长相、内容存进设定的整合测试：要先跑过 ./build.sh。用独立的设定域，不碰使用者真正的设定
set -uo pipefail
cd "$(dirname "$0")/.."
BIN="Xtopbar.app/Contents/MacOS/Xtopbar"
SUITE="xtopbar.lookstorage"
grep -aq -- "--test-look-storage" "$BIN" 2>/dev/null || { echo "✗ 执行档不支援 --test-look-storage，先跑 ./build.sh"; exit 1; }
# --defaults-suite 要整份设定都换走：谁都不能绕过 Preferences 直接写真正的设定
leaks=$(grep -ln "UserDefaults\.standard" Sources/*.swift | grep -v "/Preferences.swift$")
[ -z "$leaks" ] || { echo "FAIL suiteCoversEverything：$leaks"; exit 1; }
echo "PASS suiteCoversEverything"
cleanup() { defaults delete "$SUITE" >/dev/null 2>&1; rm -f "$HOME/Library/Preferences/$SUITE.plist"; }
trap cleanup EXIT
cleanup
defaults import "$SUITE" scripts/tests/bar-frames/label-widgets.plist
perl -e 'alarm 20; exec @ARGV' "$BIN" --defaults-suite "$SUITE" --test-look-storage
