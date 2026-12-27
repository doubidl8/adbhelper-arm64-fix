#!/system/bin/sh
# 甲壳虫ADB助手 arm64 修复 · 安装脚本（手机端，需要 root）
# 用法: su -c "sh install.sh [adb64路径]"
# 不传 adb64 且同目录没有 adb64 时，会用 curl 下载 lzhiyong/android-sdk-tools v37.0.0（aarch64 静态 adb）。
set -u

PKG=com.didjdk.adbhelper
FILES=/data/data/$PKG/files
DIR=/data/adb/adbhelper-adb
SVC=/data/adb/service.d/adbhelper-adb-server.sh
HERE=$(dirname "$0")
ZIP_URL=https://github.com/lzhiyong/android-sdk-tools/releases/download/37.0.0/android-sdk-tools-static-aarch64.zip
EXTRACT=/data/local/tmp/adbhelper-sdk-extract

say() { echo "[adbhelper-arm64-fix] $*"; }

[ "$(id -u)" = "0" ] || { say "需要 root：su -c \"sh $0\""; exit 1; }
[ -d "$FILES" ] || { say "找不到 $FILES，请先安装并打开一次甲壳虫ADB助手 v1.3.1"; exit 1; }
for f in app-files-adb-wrapper.sh adbhelper-adb-server.sh; do
  [ -f "$HERE/$f" ] || { say "缺少 $HERE/$f（请把整个 scripts 目录推上来）"; exit 1; }
done

ADB64_SRC=${1:-}
if [ -z "$ADB64_SRC" ] && [ -f "$HERE/adb64" ]; then ADB64_SRC="$HERE/adb64"; fi
if [ -z "$ADB64_SRC" ] || [ ! -f "$ADB64_SRC" ]; then
  command -v curl >/dev/null 2>&1 || { say "没传 adb64 路径，且设备没有 curl。请按 README 方式 B 手动传入 adb64"; exit 1; }
  command -v unzip >/dev/null 2>&1 || { say "设备没有 unzip，请按 README 方式 B 手动传入 adb64"; exit 1; }
  TMPZ=/data/local/tmp/adbhelper-sdk-aarch64.zip
  say "下载 64 位 adb（约 17.5MB）…"
  curl -fL --retry 2 -o "$TMPZ" "$ZIP_URL" || { say "下载失败"; exit 1; }
  rm -rf "$EXTRACT"
  unzip -o -q "$TMPZ" platform-tools/adb -d "$EXTRACT" >/dev/null 2>&1 \
    || unzip -o -q "$TMPZ" -d "$EXTRACT" >/dev/null 2>&1
  ADB64_SRC="$EXTRACT/platform-tools/adb"
  rm -f "$TMPZ"
fi
[ -f "$ADB64_SRC" ] || { say "没有找到 adb64：$ADB64_SRC"; exit 1; }

CLS=$(od -An -tu1 -j4 -N1 "$ADB64_SRC" | tr -d ' \n')
MACH=$(od -An -tx1 -j18 -N2 "$ADB64_SRC" | tr -d ' \n')
if [ "$CLS" != "2" ] || [ "$MACH" != "b700" ]; then
  say "这个文件不是 AArch64 ELF64（class=$CLS machine=$MACH），换一个静态 aarch64 adb 再试"; exit 1
fi

APP_UID=$(stat -c %u "$FILES")
APP_GID=$(stat -c %g "$FILES")
CTX=$(stat -c %C "$FILES/adb")
BK="$DIR/backup/adb-orig-arm32"

say "app uid=$APP_UID ctx=$CTX"
am force-stop "$PKG" >/dev/null 2>&1

mkdir -p "$DIR/home/.android" "$DIR/tmp" "$DIR/backup"
if [ ! -f "$BK" ] && [ -f "$FILES/adb" ] && ! grep -q "ADBHELPER-ARM64-WRAPPER" "$FILES/adb" 2>/dev/null; then
  cp "$FILES/adb" "$BK" && say "已备份原 adb -> $BK"
fi

# toybox sh 在等 sleep 时会延后处理 TERM，这里直接 -9 确保旧的看门狗/旧 server 立刻退出
pkill -9 -f "adbhelper-adb-server.sh" 2>/dev/null
pkill -9 -f "adb -L tcp:5037 fork-server" 2>/dev/null
sleep 0.4

# 之前装过的话，应用 home 里有 adbkey，先留给 root server 用（保持已授权设备不掉）
if [ ! -f "$DIR/home/.android/adbkey" ] && [ -f "$FILES/home/.android/adbkey" ]; then
  cp "$FILES/home/.android/adbkey" "$FILES/home/.android/adbkey.pub" "$DIR/home/.android/" 2>/dev/null
fi

cp "$ADB64_SRC" "$DIR/adb64" || { say "复制 adb64 到 $DIR 失败"; exit 1; }
chmod 755 "$DIR/adb64"
cp "$HERE/adbhelper-adb-server.sh" "$SVC" || { say "写 $SVC 失败"; exit 1; }
chmod 755 "$SVC"

mkdir -p "$FILES/home/tmp"
cp "$ADB64_SRC" "$FILES/adb64" || { say "复制 adb64 到应用失败"; exit 1; }
cat "$HERE/app-files-adb-wrapper.sh" > "$FILES/adb" || { say "写包装脚本失败"; exit 1; }
chown "$APP_UID:$APP_GID" "$FILES/adb" "$FILES/adb64"
chmod 755 "$FILES/adb" "$FILES/adb64"
chcon "$CTX" "$FILES/adb" "$FILES/adb64" 2>/dev/null
chown -R "$APP_UID:$APP_GID" "$FILES/home" 2>/dev/null
chmod 700 "$FILES/home" "$FILES/home/tmp"
chcon -R "$CTX" "$FILES/home" 2>/dev/null

say "启动 root adb server…"
HOME=$DIR/home TMPDIR=$DIR/tmp "$DIR/adb64" start-server >/dev/null 2>&1
sleep 0.5

# 同步 adbkey 到应用（root server 若新生成 key，应用端也拿同一份）
if [ -f "$DIR/home/.android/adbkey" ]; then
  mkdir -p "$FILES/home/.android"
  cp "$DIR/home/.android/adbkey" "$DIR/home/.android/adbkey.pub" "$FILES/home/.android/" 2>/dev/null
  chown -R "$APP_UID:$APP_GID" "$FILES/home" 2>/dev/null
  chmod 600 "$FILES/home/.android/adbkey" 2>/dev/null
  chmod 644 "$FILES/home/.android/adbkey.pub" 2>/dev/null
  chcon -R "$CTX" "$FILES/home" 2>/dev/null
fi

nohup /system/bin/sh "$SVC" >/dev/null 2>&1 &
sleep 1

say "完成。当前状态："
ps -A -o PID,UID,NAME,ARGS 2>/dev/null | grep -E "fork-server|adbhelper-adb-server" | grep -v grep
say "请重新打开甲壳虫ADB助手。"
case "$ADB64_SRC" in "$EXTRACT"/*) rm -rf "$EXTRACT" ;; esac
