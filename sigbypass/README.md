# 甲壳虫ADB助手 1.3.1 arm64 改版（免 root，已绕过签名自校验）

> 非官方改版，基于官方 v1.3.1 做最小改动，仅供把旧版跑在纯 64 位 Android 设备上的兼容用途。
> 原应用及其代码版权归 甲壳虫ADB助手（didjdk）所有；如原作者有异议会移除本改版。
> 当前只在 **魅族 21 Pro · Android 16 (arm64-v8a only)** 上完整实测。

## 下载

**[adbhelper-1.3.1-arm64-sigbypass.apk](https://github.com/doubidl8/adbhelper-arm64-fix/releases/download/v1.3.1-arm64-sigbypass/adbhelper-1.3.1-arm64-sigbypass.apk)**

- 大小：8,807,868 B
- SHA-256：`74186C0ACFF0B1A071BC7A5B9E406107A996F9B738B57B19B0070C98715B0AA4`
- 包名 `com.didjdk.adbhelper`，versionName `1.3.1`，versionCode `17`
- 自签名证书：`CN=ADBHelper ARM64 Fix, O=community, C=CN`（SHA256 `7FCC953B7659C81BEAFD70906063EC0D1310BE096339C977CC4157B61BBCF1BC`）
- 已通过 zipalign 与 APK 签名方案 v1/v2/v3 校验（uber-apk-signer 1.3.0）

校验下载文件（Windows PowerShell）：

```powershell
Get-FileHash .\adbhelper-1.3.1-arm64-sigbypass.apk -Algorithm SHA256
# 应为 74186C0ACFF0B1A071BC7A5B9E406107A996F9B738B57B19B0070C98715B0AA4
```

## 改了什么

原版 APK 只改了两处：

1. **`assets/adb`** → 自解压 shell 脚本 + 修好的 **accept4 aarch64 adb**（9,831,634 B）。首次运行时把后面附带的 aarch64 adb 写到 app 自己的 `files/adb64`，设置 `HOME`/`TMPDIR` 到 `files/home` 后 `exec` 它；server 进程属于 app 自身 uid，**不需要 root**。
2. **`lib/arm64-v8a/libadbhelper.so`** → 偏移 `0x1dd80` 的 4 字节 `ff4305d1`（`sub sp, sp, #0x150`）改成 `c0035fd6`（`ret`）。这是 native 签名校验函数 `b.s.m.s` 的入口，直接返回以跳过签名自校验。

其余文件与原版一致；`lib/armeabi-v7a/libadbhelper.so` 未改（所以 32 位设备不适用）。

## 安装与首次使用

1. **先备份需要的数据**（例如旧版里的连接记录）。本改版是自签名，和官方签名不同，**不能覆盖安装官方版**：要先卸载官方版，再安装本 APK（系统会清掉旧应用数据）。
   - 有旧数据想保留的话可以先 `adb backup` 或应用内导出（如果可用）；本改版尚未测试恢复旧版数据。
2. 启动后按系统提示：
   - 「允许 USB 调试?」→ 建议先勾选 **「永远允许这台计算机进行调试」** 再点「允许」；否则每次重启 adb 服务可能都会再弹授权框。
   - 「用户协议和隐私政策」→ 点「同意并继续」。
3. 首页应显示「已连接1个设备 / 设备名 / emulator-5554」。右上角 ⋮ →「重启adb服务」应该可用且不再弹 USB 授权。

`emulator-5554` 是 app 的 adb server 连本机 adbd 的自检项，正常。

## 为什么需要这个改版

### 1. 原版自带的 adb 是 32 位的

v1.3.1 的 `assets/adb`（运行时解压到 `files/adb`）是 ARM 32 位 ELF。`ro.product.cpu.abilist` 只有 `arm64-v8a` 的纯 64 位设备执行会报 `not executable: 32-bit ELF file`，首页一直停在「启动adb服务...」。

### 2. 换了 64 位 adb 还会被 seccomp 杀

Android 给 untrusted app 的 seccomp 只允许 `accept4`，不允许 `accept()`；AOSP adb 的 `adb_socket_accept()` 用的正是 `accept()`。所以 server 一收到第一个客户端（`devices -l` / `connect`）就触发 **SIGSYS(31)** 整体退出，app 界面永远「正在连接」。

修复：fork [lzhiyong/android-sdk-tools](https://github.com/lzhiyong/android-sdk-tools)，把 `adb_socket_accept()` 里的 `accept()` 换成 `accept4(..., SOCK_CLOEXEC)`（补丁 `patches/adb-seccomp-accept4.patch`），由 [doubidl8/android-sdk-tools-seccomp](https://github.com/doubidl8/android-sdk-tools-seccomp) 的 GitHub Actions 构建 aarch64 静态 adb。
本改版内置的那份 adb：9,831,200 B，SHA-256 `500F9B7C86F885DE0A39CE49093C242520615E7B35F01CE22DE677F33E2F0605`。

### 3. 重打包会被签名自校验拦下

任何重签名（实测**只重签名、assets 原封不动**的官方包也一样）都会在启动约 0.3 秒后自己 `finish()` 闪退，接着 `ConnectActivity.onDestroy` 的 `unregisterReceiver` 抛 `Receiver not registered`。

Frida 动态定位到的链路（官方版）：

```
ConnectActivity.onCreate (native)
  → b.s.m.s(String apkPath) (native, JNI 符号 Java_b_s_m_s__Ljava_lang_String_2)
      → JarFile 打开自身 APK，读 AndroidManifest.xml / META-INF/MANIFEST.MF / KEY0.SF / KEY0.RSA 做 JAR 验签
      → Java b.s.m.I(byte[]) 对 signer 证书 DER（785 字节）算 SHA-1
      → 与官方证书指纹比对：FC93BD774657D41804E2D8846AA60476A2FFB0F9
```

重签后证书指纹变了 → 校验失败 → 调 `finish()`。把官方版的 `b.s.m.s` 临时 hook 成空操作后 app 仍正常前台存活，说明它是纯校验、跳过不影响功能。

**绕过方式**：只把 `lib/arm64-v8a/libadbhelper.so` 里 `Java_b_s_m_s__Ljava_lang_String_2` 入口第一条指令改成 `ret`（文件偏移/虚拟地址均为 `0x1dd80`；`ff4305d1` → `c0035fd6`）。函数直接返回，不读 APK 也不算摘要。

验证：
- 改版进程里读 `libadbhelper.so` 基址 + `0x1dd80` 得到 `c0035fd6fc6f0fa9`；
- 启动期间 `b.s.m.I` 与 `Activity.finish` 的 hook 均 0 次触发；
- 全新安装（不恢复旧数据）app 正常停留在 ConnectActivity 并显示已连接 1 个设备。

## 构建方法

以下脚本在本仓库 `sigbypass/tools/`，路径按你的环境调整。

```sh
# 0) 自备：官方 base.apk（v1.3.1 / versionCode 17）、accept4 版 aarch64 adb（来自上面的 seccomp 仓库 CI 产物）
#    以及 apksigner 或 uber-apk-signer、任意自己的签名 keystore。

# 1) 生成自解压 assets/adb（shell 头 + ELF 载荷）
python sigbypass/tools/make_selfextract.py accept4-adb assets-adb-selfextract

# 2) 用官方 base.apk 替换 assets/adb，产出未签名 APK（去掉原 META-INF 签名）
python sigbypass/tools/repack_apk.py official-base.apk assets-adb-selfextract unsigned-1.apk

# 3) 给 lib/arm64-v8a/libadbhelper.so 打签名校验绕过补丁
python sigbypass/tools/apply_sigbypass_patch.py unsigned-1.apk unsigned-2.apk

# 4) 对齐 + 签名（例子，uber-apk-signer 1.3.0）
java -jar uber-apk-signer-1.3.0.jar --apks unsigned-2.apk \
  --ks your.keystore --ksAlias youralias --ksPass yourpass --ksKeyPass yourpass --out dist

# 5) 自己校验
java -jar uber-apk-signer-1.3.0.jar --onlyVerify --apks dist/<signed>.apk
sha256sum dist/<signed>.apk
```

`apply_sigbypass_patch.py` 只改上述 4 字节，并会断言原始字节与长度匹配（arm64 库 1,799,592 B）。

## 实测记录（2026-12-31，魅族 21 Pro · Android 16）

- 卸载官方版 → `adb install` 本 APK 成功；**全新安装、不恢复旧数据**首次启动按提示点 USB 授权「允许」+「永远允许」+ 隐私协议「同意并继续」后，首页显示「已连接1个设备 / MEIZU_21_Pro / emulator-5554」。
- app 自己从 assets 解出 `files/adb64`（accept4 aarch64 adb）和 `files/home`；`adb64` 以 app 自身 uid 监听 `127.0.0.1:5037`。
- 右上角「重启adb服务」：adb64 pid 23505 → 24006；勾「永远允许」后再重启 24006 → 24260，无弹窗，界面仍显示已连接 1 个设备。
- `am force-stop` 后冷启动：app pid 24493，adb64 pid 24622 自动起并监听 5037，首页已连接，logcat 无 FATAL / 无 `Receiver not registered`。
- 安装到手机的 APK sha256 与上面发布文件一致。
- 连接另一台手机也验证过：从 112 用 app 连接 Xiaomi M2102J2SC（Android 13，adb TCP 5555）→ 手动授权后「刷新设备列表」显示「已连接2个设备 / M2102J2SC / 11.1.1.111:5555」+ 本机 emulator-5554；点进去设备信息页正常显示 Android 13、1080 x 2340、SM8250、11.23 GB RAM。前提见下面 FAQ：目标机 USB 调试开关要开着、并手动允许 112 的 key。

## 常见问题

**连另一台手机时 app 一直转圈，但两台手机 ping 得通？**

多半是目标手机还没授权 112 的 adb key（在 112 的 `adb64 devices -l` 里目标机显示 `unauthorized`，`adb64 connect` 第一次会报 `failed to authenticate to ...`，之后再 connect 只回 `already connected`、状态仍是 unauthorized）。

常见诱因：目标手机曾开过 `adb tcpip 5555`（`service.adb.tcp.port=5555` 还在、端口也通），但它的 **「USB 调试」总开关是关的**（`settings get global adb_enabled` 返回 0）。这时新 key 来了不会弹「允许 USB 调试吗」的授权框，app 就一直等、一直转圈。

处理办法（2026-12-31 实测于 Xiaomi M2102J2SC / Android 13）：

1. 在目标手机打开 设置 → 开发者选项 → **USB 调试**（或通过已授权的 adb 执行 `settings put global adb_enabled 1`）。
2. 在 112 上重新连接：`adb disconnect <目标IP>:5555` 再 `adb connect <目标IP>:5555`（app 自带的 adb64 在 `/data/data/com.didjdk.adbhelper/files/adb64`，用 app 的 `HOME=.../files/home`；或者在目标机点允许后直接重试）。
3. 目标手机会弹「允许 USB 调试吗？」→ 建议勾 **「永远允许这台计算机进行调试」** 再点「允许」；手动授权后确认 `adb64 devices -l` 里目标机变成 `device`。
4. 回到 112 的 app 点右上角 ⋮ → **刷新设备列表**（列表不会自动更新），应显示「已连接2个设备」；点目标设备卡片能打开「设备信息」页。

（注：用命令行 `adb connect` 手动连上的设备，app 界面也不会自动刷新列表，同样要点「刷新设备列表」。）

**远程控制一直黑屏转圈？（v1.3.1 稳定版的已知问题；v1.4.0 已把甲壳虫里的远程控制换成 scrcpy 5.0.1）**

v1.3.1 内置的仍是 scrcpy 1.18，**远程控制在目标机息屏后无法保持画面**。实测（魅族 21 Pro → Xiaomi M2102J2SC / Android 13，2026-12-31）：

- 远程控制启动时 scrcpy server 会唤醒目标机并能够显示其锁屏画面；但目标机约 10 秒无操作后自动变暗/息屏（Doze），画面随即冻结（停在息屏前最后一帧），稍后 app 报 `SocketException: Broken pipe`，`RemoteActivity` 剩黑屏/转圈。
- 内置 1.18 的 `stay_awake` 只在插电时有效；直接换 scrcpy 4.1 server 会报 `The server version (4.1) does not match the client (1.18)`（参数/协议都变了），不能单文件升级。
- v1.3.1 只能规避：远程控制期间保持目标机解锁并保持操作。

**最新版本 [v1.4.1-arm64-scrcpy501](https://github.com/doubidl8/adbhelper-arm64-fix/releases/tag/v1.4.1-arm64-scrcpy501)：修 Android 13 / MIUI 打开约 6 秒后闪退（scrcpy 5.0.1 嵌入版）**

- **下载**：`adbhelper-1.4.1-arm64-scrcpy501.apk`（16,742,401 B，SHA-256 `8848B6A7ED657036A79328D3139C300CADFEBFB32C68AFF5263CDADD8DA8660D`，versionName **1.4.1** / versionCode 19，包名仍是 `com.didjdk.adbhelper`）
- 修了什么：Android 13 上甲壳虫启动时会用 `files/c.apk` 的 `com.didjdk.adbhelper.Check` 读自己 APK 的签名证书 SHA1 指纹跟官方比对；改版重签名（`AB6D8A4C…`）被判非官方 → 自己 finish（看起来就是闪退）。1.4.1 在 `MyApplication.onCreate` 挂 `SignFix` watcher，把甲壳虫写出的 `files/c.apk` 换成内置补丁版（Check 固定输出官方指纹 `FC93BD77…`），其它逻辑没动。111 实测 `EmbedSignFix: patched Check helper installed` 后正常存活；112（Android 16）本来不走这条检查（本轮离线未回归）。
- 下面 1.4.0 的功能（远程控制 5.0.1、音频、全屏、画面比例、导航栏、熄屏控制）1.4.1 全保留；可直接覆盖安装。源码 fork 已到 commit `2cd3f54`。

**v1.4.0 [v1.4.0-arm64-scrcpy501](https://github.com/doubidl8/adbhelper-arm64-fix/releases/tag/v1.4.0-arm64-scrcpy501)：把甲壳虫里的远程控制换成 scrcpy 5.0.1（单 APK，嵌入替换）**

- **下载**：`adbhelper-1.4.0-arm64-scrcpy501.apk`（16,738,247 B，SHA-256 `9BF4FEF0896BE01F71B55419F7A9209E58E804F1DE113BF0F995BE1C610E0E13`，versionName **1.4.0** / versionCode 18，包名仍是 `com.didjdk.adbhelper`）
  - 2027-01-01 03:05 更新：接入**音频转发（默认开，raw PCM）**、全屏显示、画面比例、导航栏（悬浮/底部/不显示 → 返回/主页/多任务三键）、熄屏控制（**03:08 补测：实测生效**——111 的 SurfaceFlinger `powerMode` 变 Off 并持续 30 秒以上，镜像画面仍刷新，退出后恢复 On）；部署改用甲壳虫自己的 adb CLI（push/shell，setsid 脱离会话）+ 记住 serial 的 adb server 自愈。
- **装法**：直接覆盖安装到 v1.3.1-arm64-sigbypass 上（同一 keystore 签名，数据保留；仍是自签名，装过官方版需先卸载）。
- **用法不变**：甲壳虫里连上目标机 → 点设备卡片 → 「远程控制」→「连接」。此时启动的已是嵌入的 **scrcpy 5.0.1 客户端**（不再是 1.18）：`EmbedRemoteActivity` → 用甲壳虫自己的 adbkey 连目标机（111 已授权过则免重新授权）→ 推 5.0.1 server → 解码显示；**保持活跃默认常开**（server 每 4 秒调 `PowerManager.userActivity()`），目标机不再息屏冻结。
- **实现**：fork 开源 [scrcpy-android 5.0.1](https://github.com/xlzhen-940218/scrcpy-android-5.0.1) 的客户端（[源码](https://github.com/doubidl8/scrcpy-android-adbhelper)，commit `baeecd9`，[DSH-CHANGES.md](https://github.com/doubidl8/scrcpy-android-adbhelper/blob/main/DSH-CHANGES.md)）→ 客户端类作为 classes2..10.dex 并入甲壳虫改版 APK；把 h0「连接」的 Intent 指向新 Activity `com.didjdk.adbhelper.embed.EmbedRemoteActivity`（manifest 已登记）；`assets/scrcpy_server` 换成 5.0.1 server（735,470 B）。甲壳虫旧的 1.18 远程类保留在 dex 中但不再被调用。
- **实测**（2027-01-01，112 魅族 21 Pro → 111 Xiaomi M2102J2SC）：甲壳虫 UI 点「连接」→ 进入 `EmbedRemoteActivity` → `get-serialno → 11.1.1.111:5555` → server 部署成功（`SendAdbCommands res=0`）→ 显示 111 实时画面（1080x2340 / 2340x1080 随目标旋转）；把 111 `screen_off_timeout` 临时设 15000，空闲 30 秒仍 `Awake`、`mLastUserActivityTime` 每 ~4 秒被刷新。测完已恢复 300000。
- **已知限制**：嵌入版接了 连接→镜像显示→触控点击→保活 + 音频（默认开）+ 全屏显示 + 画面比例 + 导航栏（悬浮/底部/不显示）+ 熄屏控制（已实测生效，见上；判据是 `dumpsys SurfaceFlinger --displays` 的 `powerMode`，不是 `dumpsys power` 的 `mWakefulness`/screencap）；兼容模式（旧版=截图轮询）未实现；固定 h264、码率读 UI 的 12 Mbps、maxSize 读 UI；仅支持 Wi-Fi ADB（USB OTG 的 serial 不是 host:port）。其它机型未验证。
- 说明：之前发布的 [v1.4.0-remote](https://github.com/doubidl8/adbhelper-arm64-fix/releases/tag/v1.4.0-remote)（独立 App「ADB 远程控制」，包名 `org.las2mile.scrcpy`）是同一套 5.0.1 客户端的独立打包版，**可不用装**；只要甲壳虫内替换就直接用 v1.4.0-arm64-scrcpy501 这一个 APK。

## 已知限制

- **仅 arm64-v8a 设备**：adb accept4 补丁与自解压负载只有 aarch64；v7a 的 libadbhelper.so 未打补丁。x86/x86_64 设备不适用。
- **仅针对 v1.3.1（versionCode 17）与 v1.4.0 嵌入版（versionCode 18，在 v1.3.1 改版基础上重建）**：其他版本签名校验位置可能不同，未测。
- 自签名 ≠ 官方签名，**不能覆盖安装官方版**；首次必须先卸载官方版（清应用数据）。之后用同一个 keystore 签的新改版可覆盖升级。
- 依赖 app 进程运行 adb server：**未测试整机重启后的自启动**（改版不再依赖 root / KernelSU / service.d）。
- 只在上述一台手机与系统上实测；其他厂商系统可能还有自己的「USB 安装拦截 / 后台限制」，未验证。安装被拦时检查系统的 USB 安装/USB 调试安全设置，或多次点「允许」。
- 官方应用更新后请重装官方版；本改版不会跟着更新。
- 修改 APK 与重新签名可能违反原应用的许可/条款，仅供个人兼容使用，请自行评估风险；如原作者要求会删除发布。

## 相关链接

- 原项目：[didjdk/adbhelper](https://github.com/didjdk/adbhelper)（issue #25、#20 为同类纯 64 位设备反馈）
- root 脚本方案（旧）：本仓库根目录 [README](../README.md)
- accept4 adb 的构建：[doubidl8/android-sdk-tools-seccomp](https://github.com/doubidl8/android-sdk-tools-seccomp)
