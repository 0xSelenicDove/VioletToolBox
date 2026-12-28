<div align="center">

<img src="Resources/logo.ico" width="112" alt="VioletToolBox Logo">

# 紫罗兰工具箱 Swift 版 · VioletToolBox for macOS

**原生 SwiftUI 编写的 Android 工具箱**

[功能](#功能) · [安装](#安装) · [构建](#构建) · [完整移植版](https://github.com/0xSelenicDove/VioletToolBox/tree/macos-main) · [Windows 官方版](https://github.com/Smart-Paocai/VioletToolBox)

</div>

> **这是社区版本，不是官方发行版。** 参考官方 Windows 版 [Smart-Paocai/VioletToolBox](https://github.com/Smart-Paocai/VioletToolBox) 重新编写，
> 问题请反馈到[本仓库](https://github.com/0xSelenicDove/VioletToolBox/issues)，不要打扰上游。

> **刷机有风险。** 本版本尚未在真机上验证刷写功能，操作前请备份数据。

本分支只包含常用功能。需要 Windows 版的全部页面，请使用 [`macos-main`](https://github.com/0xSelenicDove/VioletToolBox/tree/macos-main) 分支。

## 功能

- **设备**：查看设备信息，重启到系统、Recovery、Fastboot、FastbootD 或 9008，切换 A/B 槽位，无线调试配对与连接
- **投屏**：通过 scrcpy 投屏，可调码率、帧率和大小
- **文件传输**：浏览、上传和下载手机文件
- **应用管理**：安装、卸载、冻结、解冻、清除数据、提取 APK
- **备份**：备份照片、视频、下载、文档和音乐
- **分区读写**：在 Fastboot 中写入和擦除分区，在系统（需 Root）或 Recovery 中回读分区
- **脱机修补**：用 KernelSU、ReSukiSU 或 SukiSU Ultra 修补 `boot`、`init_boot`
- **固件解包**：`payload.bin`、全量 OTA ZIP、OFP、OPS
- **断点续传**：多线程下载，中断后可继续

`modemst1`、`modemst2`、`fsg`、`fsc`、`persist` 等分区保存基带与设备标识数据，丢失后无法恢复，因此禁止写入和擦除。

暂不支持：EDL（9008）刷写、AVB 签名、Super 合并、增量 OTA、Zstandard 压缩的 Payload、通讯录备份。

## 安装

需要搭载 **Apple 芯片**的 Mac 和 **macOS 14 或更新**。目前只在 macOS 27 上测试过。

从 [Releases](https://github.com/0xSelenicDove/VioletToolBox/releases/tag/v3.7.0-swift.1) 下载 DMG，把 VioletToolBox 拖到「应用程序」；也可以自行[构建](#构建)。应用没有 Apple 公证，首次打开时需要到「系统设置 → 隐私与安全性」点「仍要打开」。

完整移植版的应用文件名相同，两个版本都要保留时，请先给其中一个改名。

应用依赖以下工具，「依赖工具」页面会显示哪些还没有安装：

```sh
brew install android-platform-tools scrcpy aria2 sevenzip
```

脱机修补还需要 macOS 版 `ksud`，请从 [KernelSU Releases](https://github.com/tiann/KernelSU/releases) 下载，放到 `~/Library/Application Support/VioletToolBox/tools/` 并添加可执行权限。

## 构建

需要 Xcode 16 或更新。

运行测试（不会连接手机）：

```sh
swift test
```

打包为 `dist/VioletToolBox.app`：

```sh
scripts/package.sh
```

| 目录 | 内容 |
| --- | --- |
| `Sources/VioletCore` | 设备操作、分区保护和固件解包，不含界面 |
| `Sources/VioletApp` | SwiftUI 界面 |
| `Resources/LKM_Patch` | KernelSU 内核模块，来自上游 |

## 致谢与许可证

感谢 [Smart-Paocai](https://github.com/Smart-Paocai) 开发紫罗兰工具箱。第三方代码的来源见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

本项目采用 GNU General Public License v3.0（GPL-3.0）或更高版本授权，详见 [LICENSE](LICENSE)。
