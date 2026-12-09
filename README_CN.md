<div align="center">

<img src="docs/images/icon.png" width="128" height="128" alt="MemPulse 应用图标" />

# MemPulse

**专为 Apple Silicon 与现代 macOS 打造的极简原生菜单栏内存监控与优化工具。**

[English](README.md) · [简体中文](README_CN.md) · [更新日志](CHANGELOG.md) · [中英推介文案](docs/PROMO.md)

[![macOS](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple&logoColor=white)](https://github.com/N1to3/MemPulse/releases/latest)
[![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-原生%20ARM64-3B82F6?logo=apple&logoColor=white)](https://github.com/N1to3/MemPulse/releases/latest)
[![Swift](https://img.shields.io/badge/Swift-5.10%20%2F%206-F05138?logo=swift&logoColor=white)](https://swift.org)
[![Release](https://img.shields.io/github/v/release/N1to3/MemPulse?color=14B8A6&label=最新版本)](https://github.com/N1to3/MemPulse/releases/latest)
[![License](https://img.shields.io/badge/License-MIT-8B5CF6)](LICENSE)
[![CI](https://github.com/N1to3/MemPulse/actions/workflows/ci.yml/badge.svg)](https://github.com/N1to3/MemPulse/actions/workflows/ci.yml)

<br />

<img src="docs/images/hero-showcase-zh.png" width="100%" alt="MemPulse 深色、浅色与精简模式展示" />

</div>

---

## 为什么做 MemPulse？

在现代 Apple Silicon Mac 上，单纯看一个“剩余内存”早已不够——真正影响流畅度的是**内核内存压力**、**内存压缩比**、**加密 Swap 占用**，以及 Chrome / Electron 应用背后几十个悄悄膨胀的 Helper 子进程。许多传统菜单栏小工具要么界面陈旧、信息残缺，要么列表刷屏，每次清理底层磁盘缓存还要反复输入密码。

**MemPulse** 使用纯原生 **Swift + SwiftUI + AppKit** 与底层 **Mach VM 内核接口**从零重写，重新定义现代 macOS 内存工具：

- **仅 3.4 MB 原生包体**：零 Electron、零第三方重型依赖、打开即用。
- **超低资源占用**：面板展开时 CPU < 1%，后台驻留时自动降频采样，几乎零开销。
- **与「活动监视器」逐字节对齐**：直连 `host_statistics64`、`proc_pid_rusage` (`ri_phys_footprint`) 与内核 `sysctl`。

---

## 核心特性

### 1. 状态栏实时监控（等宽数字绝不抖动）
- 内置 **5 种菜单栏样式**：迷你进度条 + 可用容量、芯片图标 + 可用容量、芯片图标 + 占用百分比、已用/总容量、极简环形图标。
- 全程使用等宽数字字体（`monospacedDigitSystemFont`），内存实时波动时相邻菜单栏图标**零横向跳动**。
- **左键**弹出毛玻璃主面板，**右键**直达快捷菜单（快速释放、深度清理、模式切换、独立悬浮窗、检查更新、退出）。

### 2. 与「活动监视器」同源的内存细分与实时趋势
- 多段动态环形仪表盘（点击表盘中央可在「可用容量 / 已用百分比」间切换）。
- 完整拆解：**App 内存**、**联动内存 (Wired)**、**已压缩内存（实时显示压缩比，如 `2.2x`）**、**文件缓存**、**加密交换空间 (Swap)**。
- 直读内核 `kern.memorystatus_vm_pressure_level` 与 `kern.memorystatus_level`，直观呈现**内存压力等级（正常 / 偏紧 / 告急）**与近 2 分钟平滑趋势曲线。

### 3. 快速释放 & 一次性免密深度清理
- **快速释放（免密码）**：带内核压力与 Swap 增量双熔断保护的安全用户态内存整理；一旦检测到内存压力升高或触发交换即刻中止并释放，绝不卡死系统。
- **深度清理（一次授权，永久免密）**：调用系统原生 `/usr/sbin/purge` 刷新底层磁盘缓存。只需在首次点击或偏好设置中授权一次，即通过 `visudo -cf` 校验后写入最小权限规则（`/etc/sudoers.d/mempulse-purge`，严格限定仅放行无参 `/usr/sbin/purge ""`），以后点击深度清理**零密码弹窗、秒级完成**，也可随时在偏好设置中一键撤销。

### 4. 内存大户多进程聚合
- 采用与系统活动监视器一致的真实物理占用指标 `ri_phys_footprint`（而非失真的传统 RSS）。
- 自动将 Google Chrome、VS Code、Electron、Safari 等应用与其几十个 Helper 子进程聚合为单行，显示进程数量与总占用；点击可展开定位具体泄漏的单个子进程。
- 悬停支持**温和退出**与**强制退出**，并内置系统关键进程保护（自动隐藏 `loginwindow`、`WindowServer`、`Finder`、`Dock` 的终止按钮，杜绝误杀注销）。

### 5. 闲置应用监测与白名单
- 基于 `NSWorkspace` 实时追踪前台切换事件，精准记录每个应用的真实后台闲置时长。
- 超时自动高亮汇总（支持 5m / 15m / 30m / 60m / 2h 阈值），支持**一键退出全部闲置应用**，并可一键将微信、音乐、终端、访达等常驻应用加入忽略白名单。

### 6. 内置一键更新 & 多形态自由切换
- 支持一键切换**完整视图 / 精简模式**，以及可**置顶的独立悬浮窗口**；原生适配深色、浅色与跟随系统主题，支持简体中文 / English 实时切换与开机自启动。
- **内置 GitHub Releases 一键更新**：支持启动自动检测与手动检查更新，内置下载进度条、**SHA-256 哈希完整性校验**、**代码签名校验**、带失败自动回滚的原子替换安装与自动重启。

<div align="center">
  <img src="docs/images/preferences-zh.png" width="380" alt="MemPulse 偏好设置：免密深度清理与内置一键更新" />
</div>

---

## 安装方式

### 方式一：下载 DMG 直接安装（推荐）
1. 前往 [GitHub Releases](https://github.com/N1to3/MemPulse/releases/latest) 下载最新的 `MemPulse-x.y.z-arm64.dmg`。
2. 双击打开镜像，将 **MemPulse.app** 拖入 **Applications（应用程序）** 文件夹。
3. 在聚焦搜索（Spotlight）或应用程序中打开即可使用。

> **首次打开提示说明（开源自签名构建）**：如 macOS 提示“无法验证开发者”，请右键点击 `MemPulse.app` 选择「打开」，或在终端执行：
> ```bash
> xattr -cr /Applications/MemPulse.app
> ```

### 方式二：从源码一键编译
仅需 **macOS 14.0+** 与 **Swift 5.10+**（仅安装 Xcode Command Line Tools 即可，无需完整 Xcode）：

```bash
git clone https://github.com/N1to3/MemPulse.git
cd MemPulse
chmod +x Scripts/build_app.sh Scripts/generate_icon.swift
./Scripts/build_app.sh
cp -R dist/MemPulse.app /Applications/
open /Applications/MemPulse.app
```

---

## 安全说明：免密深度清理如何工作？

- **零常驻 root 守护进程**：不会在后台驻留任何高权限服务。
- **最小权限受限规则**：仅在你显式通过触控 ID / 管理员密码授权一次后，先通过 `/usr/sbin/visudo -cf` 校验语法，再原子写入 `/etc/sudoers.d/mempulse-purge`（`0440 root:wheel`），且严格限定仅放行无参的系统签名命令：
  ```sudoers
  <username> ALL=(root) NOPASSWD: /usr/sbin/purge ""
  ```
- **随时可撤**：在「偏好设置 → 深度清理免密授权」中点击「撤销授权」即可立即删除该规则文件。

---

## 版本迭代与自动发布体系

项目遵循 [语义化版本（SemVer）](https://semver.org/lang/zh-CN/) 并内置完整发布脚本与 GitHub Actions CI/CD：

```bash
./Scripts/release.sh 1.1.0
```

执行后自动完成：全量单元测试 → 更新 `VERSION` → 构建并校验产物 → 创建 `v1.1.0` 标签并推送 → 触发 `.github/workflows/release.yml` 自动发布 `.dmg`、`.zip` 与 `SHA256SUMS.txt`，所有已安装用户均可直接在 App 内**一键更新**升级。

---

## 致谢

曾经使用并参考了 MM3，致敬 🫡

---

## 开源协议

基于 [MIT License](LICENSE) 开源。欢迎提 Issue、PR 与 Star 支持！
