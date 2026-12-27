#!/system/bin/sh
# ADBHELPER-ARM64-WRAPPER (marker - do not remove)
# 甲壳虫ADB助手 files/adb 包装脚本。需要 root 常驻 adb server（见 install.sh）。
D=/data/data/com.didjdk.adbhelper/files
HOME=$D/home
TMPDIR=$D/home/tmp
export HOME TMPDIR
case " $* " in
  *" kill-server "*) exit 0 ;;
  *" start-server "*) echo "* daemon started successfully"; exit 0 ;;
esac
exec "$D/adb64" "$@"
