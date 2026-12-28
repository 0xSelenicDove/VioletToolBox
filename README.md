<div align="center">

<img src="VioletToolBox/logo2.ico" width="112" alt="VioletToolBox Logo">

# 紫罗兰工具箱 macOS 版 · VioletToolBox for macOS

**Android 搞机工具箱的 macOS 社区移植**

[功能](#功能一览) · [安装](#安装) · [与 Windows 版的差异](#与-windows-版的差异) · [构建](#构建) · [Windows 官方版](https://github.com/Smart-Paocai/VioletToolBox)

</div>

> **这是社区移植版，不是官方发行版。** 基于官方 Windows 版 [Smart-Paocai/VioletToolBox](https://github.com/Smart-Paocai/VioletToolBox) 修改，
> macOS 版的问题请反馈到[本仓库](https://github.com/0xSelenicDove/VioletToolBox/issues)，不要打扰上游。

> **刷机有风险。** 本移植尚未在真机上验证刷写功能，操作前请备份数据。

## 分支

| 分支 | 内容 |
| --- | --- |
| `macos-main` | 完整移植，保留 Windows 版的全部页面（C# / Avalonia） |
| `macos-swift` | 原生 Swift / SwiftUI 版，只包含常用功能 |
| `upstream` | 上游 `main` 的镜像 |

## 功能一览

### 1. 主页与设备连接

- 识别设备状态，提供快捷重启、无线调试与槽位切换。
- 底部状态栏可快捷打开终端，以及列出 USB 设备的「系统信息」。

### 2. 投屏

基于 scrcpy 的二次开发，支持：

- 虚拟按键操作与全自动投屏。
- 自由调整投屏窗口大小、帧率与清晰度。
- 自定义投屏窗口标题。

### 3. 基本刷入

- 常规镜像刷入：支持 `boot`、`init_boot` 等常用镜像，并可快捷重启。
- 解锁 / 回锁指令、小米官方线刷、设备格式化与 FRP 擦除。
- 修复 ADB 异常、强开小米 USB 安全设置。
- ADB 读取一加 DDR 版本、强开基带调试端口、切换文件传输模式。
- OPLUS OCDT 分析。

### 4. 可视刷写

- 在 ADB（开机）与 Fastboot 模式下读取设备分区表，并进行可视化读、写、擦操作。
- ADB 模式支持回读分区与 GPT，可生成供编程器刷写的 `.bin` 文件。
- 支持 `.img` 与 `.bin` 格式选择；回读后可自动生成 XML 刷写脚本。
- 支持小米线刷脚本的可视化刷写，以及 Slot A 精简模式刷写。

### 5. 欧加线刷

- 支持从云端或本地 URL 快捷提取镜像。
- **全量包模式**：普通线刷、强力线刷、AB 通刷、仅 FastbootD 模式刷写、修复 FastbootD、ARB 熔断检测、修复 Super 真死、Payload 解包。
- **售后包模式**：售后散包刷写，提供 FB 模式、FBD 模式与全自动救砖模式。

### 6. EDL 刷写

> **macOS 版只能识别 9008 设备，暂不开放读写。** 以下功能请使用 Windows 官方版，原因见[与 Windows 版的差异](#与-windows-版的差异)。

面向高通设备的 9008（EDL）模式，支持 Sahara / Firehose 通信与：

- 分区表读取、分区读 / 写 / 擦、重启到指定模式。
- 恢复出厂设置、写入 GPT、格式化指定 LUN、备份基带指纹与 GPT。
- 强开 OEM、槽位管理、读取软件信息等。

### 7. 降级助手

支持 OPPO / 一加设备 OTA 降级，兼顾官方工具效果与更高自由度：可手动复制降级包链接，并自动解析降级包版本信息。

### 8. 模块专区

- 批量从 PC 安装模块到移动设备。
- 自动识别 Root 管理器，并支持自动隐藏 Root。

### 9. 断点续传

支持多线程下载 OPLUS ColorOS 16 动态链接的 OTA 全量包。链接过期后可替换新链接继续下载。

### 10. 文件传输

- 通过 ADB 批量传入 / 传出文件。
- 批量从电脑安装 APK。
- 读取内部存储；读取设备根目录需要 Root 权限。

### 11. 脱机修补

- 不依赖 Root 管理器修补 `boot` / `init_boot`。
- OnePlus 设备全自动 Root。
- 制作 GKI 镜像、联想 AVB 签名。
- 支持非链式、链式与联想新版 AOSP 签名；可自动分析 `vbmeta`，识别设备所使用的签名类型。

### 12. 应用管理

- 读取应用列表、查看冻结应用、冻结 / 解冻指定应用。
- 提取设备中指定 APK 到 PC。
- 冻结小米系统更新、清除指定应用数据、卸载指定应用。

### 13. Android 通用工具

- 合并 OPLUS 散包 Super、解包 OFP / OPS 文件、合并 OFP 分段文件为完整 Super。
- 生成 TXT 线刷脚本，将 Android Payload 卡刷包转换为线刷模式。
- 在 TWRP Recovery 模式下读取分区表、回读 / 写入 / 擦除分区。
- 为 OPLUS 设备在线生成 OCDT 文件。

### 14. Payload

可视化读取本地文件或云端 URL 中全量包 ZIP 的信息，并按需提取内容。

### 15. 备份助手

在线备份设备中的图片、视频与通讯录。

### 16. 刷机资源

快捷下载常用刷机文件与资源。

### 17. ROM 专区

快捷下载或复制 OPPO、OPLUS、realme、魅族、联想、小米、Redmi 等设备的 OTA 卡刷包、线刷包与 Boot 镜像。

ROM 专区 API 面向开发者开放，请合理使用，勿滥用服务资源。

## 安装

需要搭载 **Apple 芯片**的 Mac 和 **macOS 14 或更新**。目前只在 macOS 27 上启动测试过。

从 [Releases](https://github.com/0xSelenicDove/VioletToolBox/releases/latest) 下载 DMG，把 VioletToolBox 拖到「应用程序」；也可以按[构建](#构建)一节自行打包。应用没有 Apple 公证，首次打开时需要到「系统设置 → 隐私与安全性」点「仍要打开」。

adb、fastboot、投屏、下载和解压依赖以下工具：

```sh
brew install android-platform-tools scrcpy aria2 sevenzip
```

其他文件放到 `~/Library/Application Support/VioletToolBox/`，用到时才需要：

| 文件 | 用途 |
| --- | --- |
| `tools/magiskboot` | 脱机修补、制作 GKI 镜像 |
| `tools/ksud`、`tools/kptools` | KernelSU、APatch 修补 |
| `tools/lpmake` | 合并 Super |
| `avbtool/` | AVB 签名密钥，来自 Windows 版发布包 |
| `OTA_113.apk`、`aapt-arm-pie` | 降级助手、应用名称读取，来自 Windows 版发布包 |

`tools/` 里的程序必须是 macOS 版本，Windows 版的 `.exe` 不能使用。

## 与 Windows 版的差异

- **EDL（9008）只识别、不读写。** macOS 不为 9008 设备提供串口，读写需要另一套 USB 通信方式。它没有经过真机测试，出错可能损坏设备，所以全部拦截。
- **小米线刷**运行刷机包自带的 `.sh` 脚本；没有 `.sh` 的刷机包无法使用。
- **安卓通用卡刷转线刷**生成 `flash.sh`，不再是 `flash.bat`。
- **DNS 修复**改用 macOS 的网络设置，需要管理员密码。
- **Neko、NDM 下载器**只有 Windows 版，请使用「断点续传」。
- **USB3.0 补丁**修改的是 Windows 驱动，macOS 不需要。
- 日志和临时文件保存在 `~/Library/Application Support/VioletToolBox/`。

## 构建

需要 .NET 11 SDK：

```sh
brew install dotnet@11
```

```sh
macos/build.sh run --project VioletToolBox/SmartTool.csproj
```

运行测试（不会连接手机）：

```sh
macos/build.sh test macos/tests
```

打包为 `dist/arm64/VioletToolBox.app`：

```sh
macos/package.sh
```

界面由 `macos/port/port_xaml.py` 从上游 XAML 转换而来，之后有手工修改。`macos/port/port_all.sh` 会重新生成并覆盖这些修改，同步上游时请先对比差异。

## 致谢与许可证

感谢 [Smart-Paocai](https://github.com/Smart-Paocai) 开发紫罗兰工具箱。第三方代码的来源见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

本项目采用 GNU General Public License v3.0（GPL-3.0）或更高版本授权，详见 [LICENSE](LICENSE)。
