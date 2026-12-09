# MemPulse Bilingual Promotional Copy / 中英文推介说明

Use these ready-to-post introductions for GitHub, V2EX, 少数派, 小红书, 即刻, Hacker News, Reddit (`r/macapps`), X (Twitter), and Product Hunt.

---

## 🇨🇳 中文推介说明

### 1. 社区长文版（适合 V2EX / 少数派 / 掘金 / 知乎）

**标题：用纯 Swift 写了一款专为 Apple Silicon 打造的现代开源 macOS 内存监控与优化工具 —— MemPulse（仅 3.4 MB，支持免密深度清理与一键更新）**

一直很想在 Mac 顶部菜单栏里放一个顺手、清爽又足够专业的内存监控工具，能直接看清 Apple Silicon 上最关键的**内存压缩比**、**加密 Swap** 和**内核压力曲线**，把 Chrome / Electron 几十个 Helper 子进程聚合起来，并且清理磁盘缓存不用每次输密码。

干脆用纯原生 **Swift + SwiftUI + AppKit** + **Mach VM 底层内核 API** 从零写了一个替代品，现已完全开源：**MemPulse**。

**核心亮点：**
- **极致轻量**：完整 `.app` 仅 **3.4 MB**，零 Electron、零第三方重依赖，后台几乎零 CPU 占用。
- **与系统「活动监视器」逐字节对齐**：直读 `host_statistics64`、`vm.swapusage`、`kern.memorystatus_level` 与 `proc_pid_rusage`，精准展示 App 内存、联动内存、压缩内存（带实时压缩比）、文件缓存、加密 Swap 与近 2 分钟实时压力曲线。
- **菜单栏 5 种样式 + 等宽数字防抖**：数值实时变化时，旁边的菜单栏图标绝不会左右乱跳。
- **Chrome / Electron 多进程聚合**：自动把一个应用的几十个子进程汇总为一行，点击可展开定位具体泄漏的 Helper 进程；同时内置系统关键进程保护，杜绝误杀 `loginwindow` / `WindowServer`。
- **快速释放 + 一次性免密深度清理**：
  - 快速释放免密码，自带内核压力与 Swap 熔断机制，不卡死系统；
  - 深度清理支持**一次授权、永久免密**（经 `visudo` 校验写入最小权限规则，仅放行无参 `/usr/sbin/purge ""`，偏好设置随时可撤销）。
- **闲置应用监测**：追踪后台闲置时长，支持白名单和一键退出全部闲置应用。
- **多形态 & 内置一键更新**：支持完整视图 / 精简模式 / 可置顶独立悬浮窗、深浅主题、中英文切换，并内置基于 GitHub Releases 的**一键自动更新**（带 SHA-256 与代码签名校验）。

**开源地址 & 下载：**
- GitHub：https://github.com/N1to3/MemPulse
- 直接下载 DMG：https://github.com/N1to3/MemPulse/releases/latest
- 开源协议：MIT（欢迎 Star & PR！）

---

### 2. 社交短文版（适合即刻 / 微博 / X 中文 / 小红书）

开源了一个我给 Mac 写的现代化原生内存监控小工具 **MemPulse**：

- 纯 Swift / SwiftUI 原生开发，打包仅 **3.4 MB**
- 菜单栏 5 种等宽防抖样式 + 2 分钟实时压力曲线
- 直接看清 Apple Silicon 的**压缩比**与**加密 Swap**
- Chrome / Electron 几十个子进程自动聚合，一键抓出内存大户 & 后台闲置应用
- **深度清理支持一次授权永久免密**，且内置 **SHA-256 校验的一键更新**

MIT 协议完全免费开源，欢迎来拿 DMG 体验：
https://github.com/N1to3/MemPulse

---

## 🇬🇧 English Promotional Copy

### 1. Launch Post (Hacker News `Show HN` / Reddit `r/macapps` / Product Hunt)

**Title: Show HN: MemPulse – A modern, 3.4 MB native Swift macOS menu bar memory monitor & optimizer for Apple Silicon**

I wanted a clean, modern macOS menu bar memory utility built specifically for Apple Silicon — one that surfaces compressed memory ratios, encrypted Swap, and kernel memory pressure at a glance, rolls up noisy Chrome/Electron helper processes into single expandable rows, and doesn't nag for a password every time you flush disk caches with `/usr/sbin/purge`.

So I built **MemPulse** from scratch in pure **Swift, SwiftUI, AppKit, and Mach VM APIs** — completely free and open source under MIT.

**What makes MemPulse different:**
- **Feather-light 3.4 MB native app**: Zero Electron, zero external dependencies, visibility-aware sampling (<1% CPU active, near-0% in background).
- **True Activity Monitor parity**: Reads `host_statistics64`, `vm.swapusage`, `kern.memorystatus_level`, and `proc_pid_rusage` (`ri_phys_footprint`) directly — showing App, Wired, Compressed (with live ratio like `2.2x`), Cached Files, Encrypted Swap, kernel memory pressure %, and a live 2-minute trend sparkline.
- **5 jitter-free menu bar styles**: Uses monospaced digits so neighboring icons never shift horizontally.
- **Multi-process app rollup**: Collapses 30+ Chrome/VS Code/Electron helpers into one clean expandable row while protecting critical system processes (`loginwindow`, `WindowServer`, `Finder`).
- **Quick Refresh + Passwordless Deep Purge**: Pressure-guarded userspace refresh (zero password), plus optional one-time Touch ID setup (`visudo`-validated `/etc/sudoers.d/mempulse-purge` strictly scoped to `/usr/sbin/purge ""`, revocable anytime) so Deep Purge runs in one click forever.
- **Inactive Apps tracker**: Detects forgotten background apps, supports whitelists, and lets you quit all idle apps at once.
- **Built-in One-Click Self-Updater**: Checks GitHub Releases, verifies SHA-256 checksums and code signatures, swaps atomically with rollback protection, and relaunches automatically.

**Links:**
- GitHub: https://github.com/N1to3/MemPulse
- Latest Release (DMG): https://github.com/N1to3/MemPulse/releases/latest

Feedback, issues, and PRs are very welcome!

---

### 2. Short Social Post (X / Twitter / Mastodon / Bluesky)

Just open-sourced **MemPulse** — a modern, 3.4 MB native Swift macOS menu bar memory monitor & optimizer built for Apple Silicon:

- 5 jitter-free monospaced menu bar styles
- Activity Monitor–accurate breakdown + compression ratio + encrypted Swap + live pressure sparkline
- Automatic Chrome/Electron helper rollup & idle-app killer
- One-click passwordless Deep Purge (strictly scoped, revocable)
- Built-in SHA-256 verified one-click auto-updater

Free & MIT licensed: https://github.com/N1to3/MemPulse
