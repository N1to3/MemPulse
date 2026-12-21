<div align="center">

<img src="docs/images/icon.png" width="128" height="128" alt="MemPulse App Icon" />

# MemPulse

**A modern, feather-light, native macOS menu bar memory monitor & optimizer — built for Apple Silicon.**

[English](README.md) · [简体中文](README_CN.md) · [Changelog](CHANGELOG.md) · [Promo Copy](docs/PROMO.md)

[![macOS](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple&logoColor=white)](https://github.com/N1to3/MemPulse/releases/latest)
[![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-Native%20ARM64-3B82F6?logo=apple&logoColor=white)](https://github.com/N1to3/MemPulse/releases/latest)
[![Swift](https://img.shields.io/badge/Swift-5.10%20%2F%206-F05138?logo=swift&logoColor=white)](https://swift.org)
[![Release](https://img.shields.io/github/v/release/N1to3/MemPulse?color=14B8A6&label=Release)](https://github.com/N1to3/MemPulse/releases/latest)
[![License](https://img.shields.io/badge/License-MIT-8B5CF6)](LICENSE)
[![CI](https://github.com/N1to3/MemPulse/actions/workflows/ci.yml/badge.svg)](https://github.com/N1to3/MemPulse/actions/workflows/ci.yml)

<br />

<img src="docs/images/hero-showcase-en.png" width="100%" alt="MemPulse Dark, Light, and Compact Mode Showcase" />

</div>

---

## Why MemPulse?

Modern Macs with Apple Silicon manage memory very differently from older systems — compressed memory ratios, encrypted Swap pressure, and dozens of Chrome/Electron helper processes matter far more than a single raw "free RAM" number. Yet most menu bar monitors either feel dated, hide key Apple Silicon metrics, flood process lists with noisy helpers, or ask for a password every time you flush disk caches.

**MemPulse** reimagines macOS memory management from scratch in pure **Swift + SwiftUI + AppKit** using direct Mach VM kernel APIs:

- **3.4 MB** native bundle — zero Electron, zero Chromium, zero third-party runtime dependencies.
- **< 1% CPU** when open, near-0% in the background via smart visibility-aware sampling.
- **100% Activity Monitor parity** — powered directly by `host_statistics64`, `proc_pid_rusage` (`ri_phys_footprint`), and kernel `sysctl`.

---

## Key Features

### 1. Jitter-Free Menu Bar Telemetry & Global Hotkeys
- **6 live menu bar styles**: Mini Progress Bar + Available RAM, **Dual-Line Compact (`Used% + Available`, ideal for notch MacBooks)**, Chip Icon + Available RAM, Chip Icon + Used %, Used/Total, or Minimal Circular Gauge.
- Strictly rendered with **monospaced digits** (`monospacedDigitSystemFont`) so neighboring menu bar icons never jump horizontally.
- Native zero-permission **Global Hotkeys** (`⌥⌘M` to toggle panel, `⌥⌘K` to run Smart Clean) plus an enhanced **right-click** menu with **Top 3 Memory Hogs quick actions**, Smart Clean, and diagnostic report export.

### 2. Activity Monitor–Accurate Breakdown & Interactive Trend
- Multi-segment glowing circular ring gauge (click center to cycle between **Available GB**, **Used %**, and **Pressure %**).
- Exact macOS breakdown: **App Memory**, **Wired Memory**, **Compressed Memory** (with live compression ratio & saved GB), **Cached Files**, and **Encrypted Swap Used / Total** — hover any tile to highlight its bar segment and view diagnostic details.
- Real-time **Kernel Memory Pressure** plotted on an interactive 2-minute gradient sparkline with **hover scrubbing** to inspect historical snapshots.

### 3. Adaptive Multi-Stage Smart Clean & Passwordless Deep Purge
- **Adaptive Smart Clean**: Automatically runs zero-allocation kernel `/usr/sbin/purge` when passwordless auth is configured, or executes fine-grained 32 MB userspace cache eviction with **plateau early-stop** and a **strict 16 MB Swap guard**, complete with a persistent post-clean analytics strip and cumulative session stats.
- **Deep Purge (One-Time Authorization)**: Flushes kernel disk buffer caches via native `/usr/sbin/purge`. Authorize **once** via Touch ID / admin password to write a tightly scoped, `visudo`-validated drop-in rule (`/etc/sudoers.d/mempulse-purge` strictly allowing only `/usr/sbin/purge ""`). Revocable anytime in Preferences.

### 4. Smart Memory Hogs Grouping, Growth Detector & Power Actions
- Measures real physical memory footprint (`ri_phys_footprint`), rolling up multi-process apps (Chrome, VS Code, Electron, Safari) into clean expandable rows while tracking a 6-minute rolling baseline to flag **rapidly growing apps (`↑ +MB`)** and surface honest Smart Advisor tips.
- Includes **Restart App (Quit & Relaunch)**, Bring to Front, Reveal in Finder, Privacy-Redacted Markdown Diagnostic Snapshot copy, Quit / Force Quit, and built-in critical macOS system process protection.

### 5. Inactive Apps Detection & Whitelist
- Tracks real foreground app activations via `NSWorkspace` notifications to measure true background idle time.
- Flags apps idle past your threshold (5m / 15m / 30m / 60m / 2h) with an amber summary banner and **Quit All Idle Apps** action.
- One-click shield button to whitelist apps you always keep running (Music, WeChat, Terminal, Finder, etc.).

### 6. Built-in One-Click Updater & Flexible Layouts
- Switch effortlessly between **Detailed Mode**, **Compact Mode**, and a **Standalone Floating Window** (with Always-on-Top pin).
- Native **Light**, **Dark**, and **System** themes + instant **English / 简体中文** language switching.
- **Built-in GitHub Releases Self-Updater**: Checks for new versions automatically or on demand, streams updates with live progress, verifies **SHA-256 checksums** and **code signatures**, atomically replaces the bundle with rollback protection, and relaunches automatically.

<div align="center">
  <img src="docs/images/preferences-en.png" width="380" alt="MemPulse Preferences with Passwordless Deep Purge and Built-in Updater" />
</div>

---

## Installation

### Option 1: Download DMG (Recommended)
1. Download the latest `MemPulse-x.y.z-arm64.dmg` from [GitHub Releases](https://github.com/N1to3/MemPulse/releases/latest).
2. Open the `.dmg` and drag **MemPulse.app** into **Applications**.
3. Launch **MemPulse** from Spotlight or Applications.

> **First-launch note (ad-hoc signed open-source build):** If macOS Gatekeeper warns that the app is from an unidentified developer, right-click `MemPulse.app` → **Open**, or run:
> ```bash
> xattr -cr /Applications/MemPulse.app
> ```

### Option 2: Build from Source
Requires **macOS 14.0+** and **Swift 5.10+** (Xcode Command Line Tools is sufficient — full Xcode is not required):

```bash
git clone https://github.com/N1to3/MemPulse.git
cd MemPulse
chmod +x Scripts/build_app.sh Scripts/generate_icon.swift
./Scripts/build_app.sh
cp -R dist/MemPulse.app /Applications/
open /Applications/MemPulse.app
```

---

## Architecture & Security

```text
Sources/
├── MemPulse/
│   └── main.swift                    # AppKit NSApplication bootstrap
└── MemPulseCore/
    ├── Models/                       # MemorySnapshot, AppSettings, LaunchAgentManager
    ├── Localization/                 # Zero-dependency English & Simplified Chinese L10n
    ├── Services/
    │   ├── MemoryTelemetry.swift     # Mach host_statistics64 & sysctl kernel telemetry
    │   ├── ProcessMonitor.swift      # libproc ri_phys_footprint + app helper rollup
    │   ├── IdleAppTracker.swift      # NSWorkspace foreground activity observer
    │   ├── MemoryCleaner.swift       # Bounded pressure-guarded Quick Refresh + Deep Purge
    │   ├── DeepPurgeAuthManager.swift# visudo-validated /etc/sudoers.d/mempulse-purge
    │   ├── UpdateManager.swift       # GitHub Releases API + SHA-256 + atomic self-updater
    │   └── MemoryStore.swift         # @MainActor state & visibility-aware sampling loop
    └── Views/                        # SwiftUI glassmorphic UI & Retina menu bar renderer
```

### How Passwordless Deep Purge Stays Safe
- No privileged background daemon is installed.
- One-time authorization runs `/usr/sbin/visudo -cf` on a temporary file before atomically writing `/etc/sudoers.d/mempulse-purge` (`0440 root:wheel`).
- The rule is strictly locked to a single Apple-signed binary with **no arguments allowed**:
  ```sudoers
  <username> ALL=(root) NOPASSWD: /usr/sbin/purge ""
  ```
- Revoke anytime in **Preferences → Passwordless Deep Purge → Revoke**.

---

## Release & Versioning Workflow

MemPulse uses [Semantic Versioning](https://semver.org/) with a fully automated GitHub Actions release pipeline:

```bash
./Scripts/release.sh 1.1.0
```

This runs unit tests, bumps `VERSION`, creates the annotated tag `v1.1.0`, pushes to GitHub, and triggers `.github/workflows/release.yml` to build and publish `.dmg`, `.zip`, and `SHA256SUMS.txt` — automatically delivered to existing users via the in-app **One-Click Updater**.

---

## Roadmap

- [x] Native SwiftUI + AppKit menu bar monitor with 5 monospaced styles
- [x] Activity Monitor–accurate breakdown, compression ratio, Swap & kernel pressure
- [x] Multi-process app rollup (Chrome / Electron / IDE helpers)
- [x] Inactive app detection, whitelist, and batch quit
- [x] One-time passwordless Deep Purge with `visudo` verification
- [x] Built-in GitHub Releases one-click updater with SHA-256 verification
- [ ] Universal Binary (`arm64` + `x86_64`) CI builds
- [ ] Homebrew Cask formula (`brew install --cask mempulse`)
- [ ] Global keyboard shortcut for Quick Refresh & Popover toggle
- [ ] Exportable memory pressure diagnostic logs

---

## Acknowledgements

Previously used and drew inspiration from MM3 — respect 🫡

---

## License

Released under the [MIT License](LICENSE). Contributions, issues, and feature requests are warmly welcome!
