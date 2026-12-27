#!/system/bin/sh
# 甲壳虫ADB助手 arm64 修复 · 卸载 / 回滚脚本（手机端，需要 root）
set -u

PKG=com.didjdk.adbhelper
FILES=/data/data/$PKG/files
DIR=/data/adb/adbhelper-adb
SVC=/data/adb/service.d/adbhelper-adb-server.sh
BK=$DIR/backup/adb-orig-arm32

say() { echo "[adbhelper-arm64-fix] $*"; }
[ "$(id -u)" = "0" ] || { say "需要 root：su -c \"sh $0\""; exit 1; }

am force-stop "$PKG" >/dev/null 2>&1
pkill -9 -f "adbhelper-adb-server.sh" 2>/dev/null
pkill -9 -f "adb -L tcp:5037 fork-server" 2>/dev/null
sleep 0.4

if [ -d "$FILES" ]; then
  APP_UID=$(stat -c %u "$FILES")
  APP_GID=$(stat -c %g "$FILES")
  CTX=$(stat -c %C "$FILES/adb")
  if [ -f "$BK" ]; then
    cp "$BK" "$FILES/adb"
    chown "$APP_UID:$APP_GID" "$FILES/adb" 2>/dev/null
    chmod 755 "$FILES/adb"
    chcon "$CTX" "$FILES/adb" 2>/dev/null
    say "已还原原 adb（$BK）"
  else
    rm -f "$FILES/adb"
    say "没找到备份 $BK；已删除 files/adb，重新打开或重装甲壳虫会自动恢复原文件（问题也会回来）"
  fi
  rm -f "$FILES/adb64"
  rm -rf "$FILES/home"
fi
rm -f "$SVC"
rm -rf "$DIR"
say "已卸载修复。重新打开甲壳虫ADB助手即可。"
