# Changelog

All notable changes to **MemPulse** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.1.0] - 2026-12-21

### Fixed / 问题修复
- **Popover & Standalone Window Sizing / 弹窗与独立窗口打开及缩放修复**：
  - Eliminated Combine `@Published` `willSet` stale-size race and `NSHostingController` auto-sizing constraint conflicts when switching between Detailed, Compact, and Preferences views.
  - Fixed status bar left-click re-open race caused by `.transient` mouseDown dismissal before `leftMouseUp` action dispatch, and added `Esc` shortcut dismissal & active sheet protection.
  - Enabled smooth top-anchored resize when toggling Compact mode inside Standalone Window, and fixed Dock restoration (`deminiaturize`) when minimized.

### Added & Improved / 新增与优化
- **Adaptive Multi-Stage Smart Clean / 多阶段自适应智能清理**：
  - Automatically prefers zero-allocation kernel `/usr/sbin/purge` when passwordless rule is configured, or runs 32 MB fine-grained userspace cache eviction with **plateau early-stop** and a **strict 16 MB Swap guard** (4x tighter protection).
  - Live cleaning stage indicators, reclaimable cache estimate pill, persistent post-clean analytics strip (cache flushed, pressure drop, duration), and cumulative session stats.
- **Interactive UI & Dual-Line Menu Bar Style / 交互视觉升级与双行状态栏样式**：
  - Added **Dual-Line Compact (`Used% + Available`)** menu bar style designed for MacBook notch displays.
  - Upgraded Ring Gauge with ambient pressure glow and 3-way metric toggle (`Available` / `Used %` / `Pressure %`), interactive hover scrubbing on the 2-minute Live Trend sparkline, and hover-linked Memory Breakdown diagnostic captions.
- **Practical Power Features / 实用增强功能**：
  - **Rapid Memory Growth Detector & Smart Advisor**: Rolling 6-minute per-app footprint tracker with `↑ +MB` growth badges, `Growing` filter tab, and honest contextual optimization advice.
  - **Power Process Inspector & Menu Bar Quick Hogs**: Right-click / `⋯` actions to **Bring to Front**, **Restart App (Quit & Relaunch)**, **Reveal in Finder**, **Toggle Idle Whitelist**, and **Copy Process Info**, plus a **Top 3 Memory Hogs** submenu in the status bar context menu.
  - **Zero-Permission Global Hotkeys & Privacy-Safe Report**: Native Carbon global shortcuts (`⌥⌘M` toggle panel, `⌥⌘K` Smart Clean) and one-click redacted Markdown diagnostic snapshot export.

## [1.0.0] - 2026-12-09

### Added / 新增功能
- **Real-Time Menu Bar Monitor / 菜单栏实时监控**：5 customizable menu bar styles with monospaced digits (zero horizontal jitter), left-click glassmorphic popover, and right-click quick action menu.
- **Activity Monitor–Accurate Telemetry / 活动监视器同源内存细分**：Direct Mach `host_statistics64` & `sysctl` sampling showing App Memory, Wired Memory, Compressed Memory (with live compression ratio), Cached Files, Encrypted Swap, Kernel Memory Pressure %, and a 2-minute smooth trend sparkline.
- **Quick Refresh & Passwordless Deep Purge / 快速释放与免密深度清理**：
  - Zero-password userspace memory refresh with real-time kernel pressure & Swap safety tripwires.
  - Native `/usr/sbin/purge` Deep Purge with **one-time passwordless authorization** (`visudo`-validated `/etc/sudoers.d/mempulse-purge` restricted strictly to `/usr/sbin/purge ""`, revocable anytime in Preferences).
- **Memory Hogs Grouping / 内存大户多进程聚合**：Uses `proc_pid_rusage` (`ri_phys_footprint`) to roll up Chrome / Electron / IDE helper processes into clean expandable app rows, with search filtering, Quit / Force Quit, and built-in protection for critical macOS system processes (`loginwindow`, `WindowServer`, `Finder`, etc.).
- **Inactive Apps Monitor / 闲置应用监测**：Live foreground activation tracking, configurable inactivity threshold, ignore whitelist, and one-click "Quit All Idle Apps".
- **Flexible Layouts & Themes / 多形态与主题**：Detailed View, Compact Mode, Standalone Floating Window (with Always-on-Top pin), System / Light / Dark themes, Simplified Chinese & English localization, and Launch at Login.
- **Built-in One-Click Self-Updater / 内置一键更新**：Automatic & manual GitHub Releases check, streaming download progress, SHA-256 checksum & code-signature verification, atomic swap with rollback safety, and automatic relaunch.
