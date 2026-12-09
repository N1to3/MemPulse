# Changelog

All notable changes to **MemPulse** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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
