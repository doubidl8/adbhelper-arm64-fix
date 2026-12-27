#!/system/bin/sh
# 甲壳虫ADB助手(com.didjdk.adbhelper) arm64 修复：常驻 root adb server
# KernelSU / Magisk service.d 开机脚本；每 20 秒检查 127.0.0.1:5037 的 adb server。
DIR=/data/adb/adbhelper-adb
export HOME=$DIR/home
export TMPDIR=$DIR/tmp
mkdir -p "$HOME" "$TMPDIR"
LOG=$DIR/server.log
while true; do
  if ! /system/bin/pgrep -f "adb -L tcp:5037 fork-server" >/dev/null 2>&1; then
    echo "$(/system/bin/date '+%Y-%m-%d %H:%M:%S') (re)starting adb server" >> "$LOG"
    "$DIR/adb64" start-server >> "$LOG" 2>&1
  fi
  /system/bin/sleep 20
done
