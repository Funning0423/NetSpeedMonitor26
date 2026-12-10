# 网速显示 (NetSpeedMonitor)

一款 macOS 菜单栏网速监控应用，实时显示网络速度和应用流量统计。

## 功能特性

- ✅ 实时显示下载/上传速度
- ✅ 毛玻璃效果菜单面板
- ✅ 应用下载速度排行
- ✅ 流量使用累计统计
- ✅ 开机自启动选项
- ✅ 显示/隐藏上传下载速度
- ✅ 重置流量统计
- ✅ macOS 风格应用图标

## 截图

![Screenshot](screenshot.png)

## 系统要求

- macOS 10.13 或更高版本
- Apple Silicon 或 Intel 处理器

## 安装

### 方式一：下载发布版本

1. 前往 [Releases](../../releases) 页面
2. 下载最新版本的 `NetSpeedMonitor.dmg`
3. 打开 DMG 文件，将应用拖入 Applications 文件夹
4. 首次运行可能需要右键点击 → 打开

### 方式二：从源码构建

```bash
# 克隆仓库
git clone https://github.com/yourusername/NetSpeedMonitor.git
cd NetSpeedMonitor

# 构建
swift build -c release

# 运行
.build/release/NetSpeedMonitor
```

## 使用方法

1. 点击菜单栏图标查看详细网速信息
2. 在菜单中可以：
   - 显示/隐藏上传速度
   - 显示/隐藏下载速度
   - 设置开机自启动
   - 重置流量统计
   - 退出应用

## 技术栈

- Swift 5.5
- AppKit
- Network Framework

## 许可证

MIT License

## 贡献

欢迎提交 Issue 和 Pull Request！

---

> **归档说明 / Archive Notice**：本项目为早期网速监控版本（`Nspm26` 前身），最新演进版本与融合能力请移步 [**MemoryGuard**](https://github.com/Funning0423/MemoryGuard)。

## ⚖️ 许可、不可商用与免责声明 · License, Non-Commercial Use & Disclaimer

- **上游开源保留 · Upstream Attribution**：本仓库包含基于 MIT 协议的 `NetSpeedMonitor` 代码，原代码部分继续遵循 [`NetSpeedMonitor/LICENSE`](./NetSpeedMonitor/LICENSE)（MIT License, Copyright (c) 2024 NetSpeedMonitor）。
- **新增内容非商用许可 · Non-Commercial License for Additions**：本仓库中由作者（`Funning0423`）新增的改动与文档采用根目录 [Non-Commercial License](./LICENSE)，**仅限个人学习、研究与非商业使用**，未经书面授权禁止商业使用。
- **免责声明 · Disclaimer**：本项目按 **“现状（AS IS）”** 提供，不附带任何明示或暗示担保，使用风险由使用者自行承担。
