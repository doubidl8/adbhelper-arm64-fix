# 甲壳虫ADB助手 arm64 修复（纯 64 位 Android）

> 社区方案，**非官方**。只在 魅族 21 Pro · Android 16 · 甲壳虫ADB助手 v1.3.1 上完整实测。
>
> **2026-12-31 更新：现在有免 root 的改版 APK 了 → 见 [方案一](#方案一免-root-改版-apk推荐) / [sigbypass/README.md](sigbypass/README.md)。**
> 下面的 root 脚本方案仍然保留可用（方案二）。
>
> **2027-01-01 更新：远程控制已换成 scrcpy 5.0.1 → [v1.4.0-arm64-scrcpy501](https://github.com/doubidl8/adbhelper-arm64-fix/releases/tag/v1.4.0-arm64-scrcpy501)（单 APK，甲壳虫内嵌入替换：点「远程控制 → 连接」直接走 5.0.1 客户端，keep-active 保活解决息屏黑屏转圈；覆盖安装到 v1.3.1 改版上即可）。源码：[scrcpy-android-adbhelper](https://github.com/doubidl8/scrcpy-android-adbhelper)。**

A root workaround for [甲壳虫ADB助手](https://github.com/didjdk/adbhelper) (`com.didjdk.adbhelper` v1.3.1) stuck at “启动adb服务...” on 64-bit-only Android devices.

## 症状

- 打开甲壳虫后首页一直停在 **「启动adb服务...」**，一直转圈。
- 或者服务看似起来了，但连接设备时永远卡在 **「正在连接」**（“如设备显示是否允许调试对话框，请允许”）。
- 常见于近年的纯 64 位 SoC 手机（天玑 9400+/9300、骁龙 8 至尊版等）。上游同类 issue：[#25](https://github.com/didjdk/adbhelper/issues/25)、[#11](https://github.com/didjdk/adbhelper/issues/11)、[#20](https://github.com/didjdk/adbhelper/issues/20)、[#2](https://github.com/didjdk/adbhelper/issues/2)。

## 原因

1. **v1.3.1 自带的 adb 是 32 位的。** APK 里的 `assets/adb`（解压后位于 `/data/data/com.didjdk.adbhelper/files/adb`）是 ARM 32 位 ELF（ELFCLASS32 / EM_ARM）。纯 64 位设备上 `ro.product.cpu.abilist` 只有 `arm64-v8a`、`abilist32` 为空，执行会报 `not executable: 32-bit ELF file`。
2. **64 位 adb 放进应用后还有第二个坑：seccomp 不允许 `accept()`。** Android 给 untrusted app 的 seccomp 只允许 `accept4`，而 AOSP adb 的 `adb_socket_accept()` 用 `accept()`，所以 server 一收到第一个客户端就 **SIGSYS(31)** 退出（早期误以为是常驻 shell 把 server 回收了；实际 trace 看到的是 SIGSYS），界面永远停在「正在连接」。修复：把 `accept()` 改成 `accept4(..., SOCK_CLOEXEC)`，由 [doubidl8/android-sdk-tools-seccomp](https://github.com/doubidl8/android-sdk-tools-seccomp) CI 构建 aarch64 静态 adb。
3. **改版 APK 还有一个坑：签名自校验。** 重打包/重签名后 app 启动约 0.3 秒自己 `finish()` 闪退；`ConnectActivity.onCreate`(native) → `b.s.m.s(apkPath)`(native) 会 `JarFile` 验签，并把 signer 证书 DER 交给 Java `b.s.m.I(byte[])` 算 SHA-1 与官方证书指纹比对。把该 native 入口第一条指令改成 `ret` 即可绕过（详见 [sigbypass/README.md](sigbypass/README.md)）。

## 方案一：免 root 改版 APK（推荐）

基于官方 v1.3.1（versionCode 17）重打包：`assets/adb` 换成自解压的 accept4 aarch64 adb，`lib/arm64-v8a/libadbhelper.so` 的签名校验入口改成 `ret` 跳过自校验，自签名。

- **下载**：[v1.3.1-arm64-sigbypass release](https://github.com/doubidl8/adbhelper-arm64-fix/releases/tag/v1.3.1-arm64-sigbypass)
  - 文件 `adbhelper-1.3.1-arm64-sigbypass.apk`（8,807,868 B）
  - SHA-256 `74186C0ACFF0B1A071BC7A5B9E406107A996F9B738B57B19B0070C98715B0AA4`
- **安装**：如果装过官方版，先卸载（签名不同不能覆盖，会清应用数据，重要数据先备份）；再安装本 APK。首次启动按提示允许 USB 调试（**建议勾选「永远允许这台计算机进行调试」**，否则重启 adb 服务会再弹）、同意隐私协议。之后首页显示已连接设备即可用；app 内「重启adb服务」实测可用。
- **实测**（魅族 21 Pro · Android 16，全新安装不恢复旧数据）：adb64 以 app 自身 uid 监听 `127.0.0.1:5037`；重启 adb 服务 pid 23505→24006→24260；冷启动正常，logcat 无 FATAL。
- **限制**：仅 arm64-v8a；仅针对 v1.3.1（versionCode 17）；未测其他机型/系统；未测整机重启后的自启；未测恢复旧版数据。
- 细节、签名校验绕过位置、构建脚本与回滚：[sigbypass/README.md](sigbypass/README.md)。
- **远程控制**：v1.3.1 内置的 scrcpy 1.18 远程控制有「目标机约 10 秒无操作息屏→黑屏转圈」问题；[v1.4.0-arm64-scrcpy501](https://github.com/doubidl8/adbhelper-arm64-fix/releases/tag/v1.4.0-arm64-scrcpy501) 已把甲壳虫内的远程控制换成 **scrcpy 5.0.1 客户端 + server**（单 APK 嵌入替换，覆盖安装即可；详见 [sigbypass/README.md](sigbypass/README.md) 的 FAQ）。

## 方案二：root 脚本方案（旧）

| 位置 | 内容 |
| --- | --- |
| `files/adb64` | 静态 aarch64 adb（来自 lzhiyong/android-sdk-tools v37.0.0，`platform-tools/adb`，`Version 37.0.0-android-17.0.0_r1`，约 9.9 MB） |
| `files/adb` | 包装脚本：设置 `HOME`/`TMPDIR` 到应用可写目录；忽略 `kill-server`/`start-server`；其余参数 `exec` 给 `files/adb64` |
| `files/home/` | HOME、TMPDIR 以及 adbkey（与 root server 共用，这样之前授权过的设备不用重新授权） |
| `/data/adb/adbhelper-adb/` | root 常驻 adb server 用的 `adb64`、`home/`、`tmp/`、备份与日志 |
| `/data/adb/service.d/adbhelper-adb-server.sh` | KernelSU / Magisk 开机脚本：每 20 秒检查 `127.0.0.1:5037` 的 adb server，没了就 `start-server` |

（`files/` 指 `/data/data/com.didjdk.adbhelper/files/`）

## 安装

### 前置

- 已安装并打开过一次 **甲壳虫ADB助手 v1.3.1**（`com.didjdk.adbhelper`）
- root，`su` 可用；`service.d` 会开机执行（KernelSU / Magisk 都支持）
- 约 30 MB 可用空间

### 方式 A：设备自己下载（设备有 `curl` 和 `unzip` 时最省事）

把本仓库的 `scripts/` 目录放到手机的 `/data/local/tmp/adbhelper-arm64-fix/scripts/`，例如：

```sh
adb push scripts /data/local/tmp/adbhelper-arm64-fix/scripts
adb shell su -c "sh /data/local/tmp/adbhelper-arm64-fix/scripts/install.sh"
```

脚本会自动从 [lzhiyong/android-sdk-tools v37.0.0](https://github.com/lzhiyong/android-sdk-tools/releases/tag/37.0.0) 下载 `android-sdk-tools-static-aarch64.zip`（约 17.5 MB，SHA256 `F6A4783F86E4EDB164DF6E5444681F817039F5A75F626299E55904E82795E234`）并解出 `platform-tools/adb`。

### 方式 B：电脑下载后手动传入（设备没有 curl 时）

1. 电脑下载上面的 zip，解压出 `platform-tools/adb`。
2. 推到手机：

```sh
adb push scripts /data/local/tmp/adbhelper-arm64-fix/scripts
adb push platform-tools/adb /data/local/tmp/adbhelper-adb64
adb shell su -c "sh /data/local/tmp/adbhelper-arm64-fix/scripts/install.sh /data/local/tmp/adbhelper-adb64"
```

装完**重新打开甲壳虫ADB助手**。首页会显示已连接设备（常有一个 `emulator-5554` 本机自检项，这是它连本机 adbd 的结果，正常）；输入 IP 后点「连接」即可。

### 验证

```sh
adb shell su -c "ss -ltnp | grep 5037"     # 应看到 root 的 adb64 监听 127.0.0.1:5037
adb shell su -c "ps -A | grep adbhelper-adb-server"   # 看门狗在跑
```

如果在安装前用 profile 方式装过别的 adb server，先停掉，避免抢 5037。

## 卸载 / 回滚

```sh
adb shell su -c "sh /data/local/tmp/adbhelper-arm64-fix/scripts/uninstall.sh"
```

脚本会停掉 root adb server 和看门狗，把 `files/adb` 还原成原来的 32 位文件（备份于 `/data/adb/adbhelper-adb/backup/adb-orig-arm32`），并删除 `files/adb64`、`files/home`、`/data/adb/service.d/adbhelper-adb-server.sh` 和 `/data/adb/adbhelper-adb/`。

也可直接卸载重装甲壳虫恢复原状（但原问题也会回来）。

## 注意事项 / 已知限制

- **需要 root**；没有 root 的设备不适用。也可以看看 issue 里提到的替代应用（如 skyadb）。
- 只在上述一台设备上完整验证了：服务启动、设备列表、手动 `adb connect`、设备信息页、杀掉 server 后看门狗 18 秒内拉起、安装/卸载脚本。
- **整机重启后的自启没有实测**：依赖 KernelSU `service.d` 在开机时运行守护脚本（`/data/adb/service.d/` 目录在该机上是好的）。
- 甲壳虫**更新、重装或清除应用数据**会覆盖 `files/adb` 与 `files/home`，需要重新运行 `install.sh`（重装后 `files/adb` 会回到原 32 位，脚本的备份逻辑会保留首次备份，不会把备份冲掉）。
- 使用本方案后 adb server 以 root 运行，adbkey 在 `/data/adb/adbhelper-adb/home/.android/adbkey`（与应用的 `files/home/.android` 同步）；连接新设备时需在对方屏幕确认授权。
- 脚本在没有多机型验证的情况下发布，请先确认能接受 root 修改；风险自担。

## 依赖与致谢

- [lzhiyong/android-sdk-tools](https://github.com/lzhiyong/android-sdk-tools) v37.0.0 — 静态 aarch64 adb（Apache-2.0）
- [doubidl8/android-sdk-tools-seccomp](https://github.com/doubidl8/android-sdk-tools-seccomp) — accept4 补丁分支与 CI 构建；`sigbypass/` 的 release APK 内置这里编出的 aarch64 adb
- [didjdk/adbhelper](https://github.com/didjdk/adbhelper) — 甲壳虫ADB助手（改版 APK 基于其官方 v1.3.1，版权归原作者）
- AOSP adb（`packages/modules/adb`）

## 许可

本仓库的脚本与文档采用 [MIT License](LICENSE)。
