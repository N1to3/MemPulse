import Foundation

public struct L10n: Sendable {
    public let lang: AppLanguage

    public init(_ lang: AppLanguage) {
        self.lang = lang
    }

    private var zh: Bool { lang == .chinese }

    public var appName: String { "MemPulse" }
    public var subtitle: String { zh ? "现代 macOS 内存监控" : "Modern macOS Memory Monitor" }

    // Header & Tooltips
    public var detailedMode: String { zh ? "切换为完整视图" : "Detailed View" }
    public var compactMode: String { zh ? "切换为精简模式" : "Compact Mode" }
    public var popOutWindow: String { zh ? "弹出独立窗口" : "Pop Out Window" }
    public var pinOnTop: String { zh ? "窗口置顶" : "Pin on Top" }
    public var copyDiagnosticReport: String { zh ? "复制内存诊断快照" : "Copy Diagnostic Report" }
    public var diagnosticCopiedToast: String { zh ? "已复制脱敏内存诊断快照到剪贴板" : "Diagnostic snapshot copied to clipboard" }
    public var preferences: String { zh ? "偏好设置" : "Preferences" }
    public var backToDashboard: String { zh ? "返回监控" : "Back" }
    public var quitApp: String { zh ? "退出 MemPulse" : "Quit MemPulse" }

    // Pressure
    public func pressureTitle(_ level: MemoryPressureLevel) -> String {
        switch level {
        case .normal: return zh ? "压力正常" : "Normal"
        case .warning: return zh ? "内存偏紧" : "Warning"
        case .critical: return zh ? "内存告急" : "Critical"
        }
    }

    public var pressureLabel: String { zh ? "内存压力" : "Pressure" }
    public var availableLabel: String { zh ? "可用内存" : "Available" }
    public var usedLabel: String { zh ? "已用内存" : "Used" }
    public var physicalLabel: String { zh ? "物理内存" : "Physical" }
    public var freeLabel: String { zh ? "完全空闲" : "Free" }
    public var tapToSwitchMetricHint: String { zh ? "点击圆环切换显示指标" : "Click ring to switch metric" }

    // Breakdown
    public var breakdownTitle: String { zh ? "内存构成" : "Memory Breakdown" }
    public var appMemory: String { zh ? "App 内存" : "App" }
    public var wiredMemory: String { zh ? "联动内存" : "Wired" }
    public var compressedMemory: String { zh ? "已压缩" : "Compress" }
    public var cachedFiles: String { zh ? "文件缓存" : "Cached Files" }
    public var swapUsed: String { zh ? "交换空间" : "Swap Used" }
    public var encryptedTag: String { zh ? "加密" : "Enc" }

    public func breakdownCaption(for category: String, snapshot: MemorySnapshot) -> String {
        switch category {
        case "app":
            return zh
                ? "前台与后台应用的匿名工作内存（不含可清除缓存）"
                : "Anonymous working memory owned by running apps"
        case "wired":
            return zh
                ? "macOS 内核与驱动锁定内存，不可分页或压缩"
                : "Kernel & driver locked RAM that cannot be paged out"
        case "compressed":
            if snapshot.compressedSavedBytes > 0, let ratio = snapshot.compressionRatio {
                let saved = ByteFormatter.format(snapshot.compressedSavedBytes, decimals: 2)
                let orig = ByteFormatter.format(snapshot.storedInCompressorBytes, decimals: 2)
                return zh
                    ? "原始 \(orig) 压缩至当前体积 · 已为您节省 \(saved)（\(String(format: "%.1fx", ratio))）"
                    : "\(orig) compressed · Saving \(saved) (\(String(format: "%.1fx", ratio)))"
            }
            return zh ? "硬件加速内存压缩器占用的物理页" : "RAM pages held by the macOS VM compressor"
        case "cached":
            let purgeable = ByteFormatter.format(snapshot.purgeableBytes, decimals: 1)
            return zh
                ? "随时可被系统或清理引擎无损回收（含可清除页 \(purgeable)）"
                : "Reclaimable disk & file cache (includes \(purgeable) purgeable)"
        case "swap":
            if snapshot.swap.usedBytes > 0 {
                let total = ByteFormatter.format(snapshot.swap.totalBytes, decimals: 1)
                return zh
                    ? "SSD 加密交换分区已用 / 总分配 \(total)"
                    : "Encrypted SSD swap space used of \(total) allocated"
            }
            return zh ? "零交换写入 · 物理内存充裕，SSD 无额外负载" : "Zero swap used · Physical RAM is comfortably sufficient"
        default:
            return ""
        }
    }

    // Sparkline
    public var liveTrendTitle: String { zh ? "实时趋势" : "Live Trend" }
    public var lastWindow: String { zh ? "近 2 分钟 · 悬停查看" : "Last 2m · Hover to inspect" }
    public func secondsAgo(_ secs: Int) -> String {
        if secs <= 1 { return zh ? "刚刚" : "Now" }
        return zh ? "\(secs)秒前" : "\(secs)s ago"
    }

    // Actions & Multi-Stage Cleaning
    public var smartClean: String { zh ? "智能清理" : "Smart Clean" }
    public var quickRefresh: String { zh ? "快速释放" : "Quick Refresh" }
    public var refreshing: String { zh ? "正在整理..." : "Cleaning..." }
    public var deepPurge: String { zh ? "深度 Purge" : "Deep Purge" }
    public var deepPurging: String { zh ? "深度清理中..." : "Purging..." }
    public var cancel: String { zh ? "取消" : "Cancel" }

    public func cleanStageTitle(_ stage: MemoryCleanStage) -> String {
        switch stage {
        case .preparing: return zh ? "正在分析可回收页..." : "Analyzing VM pages..."
        case .quittingIdleApps: return zh ? "正在关闭长期闲置应用..." : "Closing idle apps..."
        case .reclaimingHeap: return zh ? "正在回收堆内存区..." : "Releasing heap zones..."
        case .evictingCache: return zh ? "正在安全置换陈旧缓存..." : "Evicting stale cache..."
        case .purgingKernel: return zh ? "正在执行内核 Purge..." : "Flushing kernel cache..."
        case .verifying: return zh ? "正在校验释放结果..." : "Verifying RAM gain..."
        }
    }

    public func reclaimableHint(_ bytes: UInt64) -> String {
        let formatted = ByteFormatter.format(bytes, decimals: 1)
        return zh ? "可回收缓存 ~\(formatted)" : "~\(formatted) cache"
    }

    public var smartCleanTooltip: String {
        zh ? "自适应多阶段清理：优先免密内核 Purge 或零交换安全回收陈旧缓存，达到平台期即刻完成"
           : "Adaptive multi-stage clean: uses passwordless kernel purge when authorized or swap-safe plateau-aware cache eviction"
    }

    public var deepPurgeTooltip: String {
        zh ? "调用系统 /usr/sbin/purge 清理底层磁盘文件缓存（支持一次性免密授权）"
           : "Runs /usr/sbin/purge to flush kernel disk cache (supports one-time passwordless setup)"
    }
    public var deepPurgePasswordlessTooltip: String {
        zh ? "已开启免密授权 · 一键免密清理底层磁盘文件缓存"
           : "Passwordless authorized · Flush kernel disk cache with one click"
    }
    public var deepPurgeSetupTitle: String {
        zh ? "开启深度清理免密授权？" : "Enable Passwordless Deep Purge?"
    }
    public var deepPurgeSetupMessage: String {
        zh ? "授权一次后，系统将写入受限规则（/etc/sudoers.d/mempulse-purge），仅允许免密执行系统自带的 /usr/sbin/purge。此后点击深度清理或智能清理无需再输入密码，随时可在偏好设置中撤销。"
           : "Authorize once to install a restricted rule (/etc/sudoers.d/mempulse-purge) allowing only /usr/sbin/purge with no arguments. Future Deep Purges and Smart Cleans will run with zero password prompts, and you can revoke this anytime in Preferences."
    }
    public var authorizeAndPurge: String {
        zh ? "授权一次并清理（推荐）" : "Authorize Once & Purge"
    }
    public var purgeOnceOnly: String {
        zh ? "仅本次清理" : "Purge Once Only"
    }
    public var passwordlessPurgeLabel: String {
        zh ? "深度清理免密授权" : "Passwordless Deep Purge"
    }
    public var passwordlessStatusOn: String {
        zh ? "已免密" : "Enabled"
    }
    public var passwordlessStatusOff: String {
        zh ? "未开启" : "Off"
    }
    public var enableNow: String {
        zh ? "一键授权" : "Authorize"
    }
    public var revokeNow: String {
        zh ? "撤销授权" : "Revoke"
    }
    public var passwordlessEnabledToast: String {
        zh ? "已开启深度清理免密授权，以后无需再输密码" : "Passwordless Deep Purge enabled"
    }
    public var passwordlessDisabledToast: String {
        zh ? "已撤销深度清理免密授权" : "Passwordless Deep Purge revoked"
    }

    public func cleanModeShortName(_ mode: MemoryCleanMode) -> String {
        switch mode {
        case .smartClean: return zh ? "智能清理" : "Smart Clean"
        case .quickRefresh: return zh ? "快速释放" : "Quick Refresh"
        case .deepPurge: return zh ? "深度清理" : "Deep Purge"
        }
    }

    public func reclaimedToast(bytes: UInt64, mode: MemoryCleanMode) -> String {
        let modeText = "\(cleanModeShortName(mode))" + (zh ? "完成" : " Done")
        if bytes >= 16 * 1024 * 1024 {
            let formatted = ByteFormatter.format(bytes, decimals: 2)
            return zh ? "\(modeText) · 已回收 \(formatted)" : "\(modeText) · Reclaimed \(formatted)"
        } else {
            return zh ? "\(modeText) · 当前内存已处于最佳状态" : "\(modeText) · Memory already optimal"
        }
    }

    public func cleanReportPrimary(_ result: MemoryCleanResult) -> String {
        let bytes = result.reportedReclaimedBytes
        if bytes >= 16 * 1024 * 1024 {
            let formatted = ByteFormatter.format(bytes, decimals: 2)
            return zh ? "已回收 \(formatted)" : "Reclaimed \(formatted)"
        }
        return zh ? "内存已处于最佳紧凑状态" : "RAM Already Optimal"
    }

    public func cleanReportSecondary(_ result: MemoryCleanResult, sessionTotal: UInt64, sessionCount: Int) -> String {
        var parts: [String] = []
        if result.flushedCacheBytes >= 16 * 1024 * 1024 {
            let c = ByteFormatter.format(result.flushedCacheBytes, decimals: 1)
            parts.append(zh ? "缓存 -\(c)" : "Cache -\(c)")
        }
        if result.beforePressurePercent != result.afterPressurePercent {
            parts.append(zh ? "压力 \(result.beforePressurePercent)%→\(result.afterPressurePercent)%" : "Pressure \(result.beforePressurePercent)%→\(result.afterPressurePercent)%")
        }
        parts.append(String(format: "%.1fs", result.durationSeconds))
        if sessionCount > 1 && sessionTotal >= 32 * 1024 * 1024 {
            let tot = ByteFormatter.format(sessionTotal, decimals: 1)
            parts.append(zh ? "累计 \(tot)" : "Total \(tot)")
        }
        return parts.joined(separator: " · ")
    }

    // Tabs & Process Inspector
    public var memoryHogsTab: String { zh ? "内存大户" : "Memory Hogs" }
    public var inactiveAppsTab: String { zh ? "闲置应用" : "Inactive Apps" }
    public var groupedAppsFilter: String { zh ? "按应用" : "Apps" }
    public var growingAppsFilter: String { zh ? "暴涨" : "Growing" }
    public var allProcessesFilter: String { zh ? "全进程" : "Procs" }
    public var searchPlaceholder: String { zh ? "搜索应用或 PID..." : "Filter app or PID..." }
    public func processCountBadge(_ count: Int) -> String {
        zh ? "\(count) 个进程" : "\(count) procs"
    }
    public var quit: String { zh ? "退出" : "Quit" }
    public var forceQuit: String { zh ? "强退" : "Force" }
    public var activateApp: String { zh ? "切换到前台" : "Bring to Front" }
    public var restartApp: String { zh ? "重启应用（释放膨胀内存）" : "Restart App" }
    public var revealInFinder: String { zh ? "在访达中显示" : "Reveal in Finder" }
    public var copyProcessInfo: String { zh ? "复制进程详情" : "Copy Process Info" }
    public func restartingAppToast(_ name: String) -> String {
        zh ? "正在重启「\(name)」以释放内存..." : "Restarting \"\(name)\"..."
    }
    public var processInfoCopiedToast: String {
        zh ? "已复制进程详情" : "Process info copied"
    }
    public var forceQuitTitle: String { zh ? "强制退出进程？" : "Force Quit Process?" }
    public func forceQuitMessage(_ name: String) -> String {
        zh ? "强制退出「\(name)」可能会导致未保存的数据丢失。" : "Force quitting \"\(name)\" may cause unsaved data loss."
    }
    public var noProcessesFound: String { zh ? "没有匹配的进程" : "No matching processes" }
    public var noGrowingApps: String { zh ? "暂无内存异常暴涨的应用" : "No rapidly growing apps detected" }

    // Inactive Apps
    public var activeNow: String { zh ? "当前活跃" : "Active" }
    public var idlePrefix: String { zh ? "已闲置 " : "Idle " }
    public var idleFlaggedBadge: String { zh ? "长期闲置" : "Idle" }
    public var whitelistedBadge: String { zh ? "白名单" : "Ignored" }
    public var quitAllIdle: String { zh ? "一键退出闲置" : "Quit All Idle" }
    public var noInactiveApps: String { zh ? "当前所有应用都很活跃" : "All apps are currently active" }
    public func idleSummary(count: Int, bytes: UInt64, minutes: Int) -> String {
        let mem = ByteFormatter.format(bytes, decimals: 1)
        if zh {
            return "\(count) 个应用闲置超 \(minutes) 分钟，共占 \(mem)"
        } else {
            return "\(count) apps idle >\(minutes)m using \(mem)"
        }
    }
    public var addWhitelist: String { zh ? "加入闲置白名单" : "Ignore in Idle Monitor" }
    public var removeWhitelist: String { zh ? "移出闲置白名单" : "Remove from Ignore List" }

    // Preferences
    public var sectionMenuBar: String { zh ? "菜单栏、外观与快捷键" : "Menu Bar, Theme & Shortcuts" }
    public var menuBarStyleLabel: String { zh ? "状态栏样式" : "Menu Bar Style" }
    public var themeLabel: String { zh ? "外观主题" : "Theme" }
    public var languageLabel: String { zh ? "界面语言" : "Language" }
    public var refreshIntervalLabel: String { zh ? "采样频率" : "Refresh Rate" }
    public var globalHotKeysLabel: String { zh ? "全局快捷键 (⌥⌘M 面板 / ⌥⌘K 清理)" : "Global Hotkeys (⌥⌘M / ⌥⌘K)" }
    public var showInDockLabel: String { zh ? "在程序坞显示图标" : "Show Icon in Dock" }
    public var launchAtLoginLabel: String { zh ? "开机自动启动" : "Launch at Login" }

    public var sectionAutomation: String { zh ? "智能清理与提醒" : "Smart Cleaning & Alerts" }
    public var smartCleanIdleLabel: String { zh ? "智能清理时同步关闭长期闲置应用" : "Close Flagged Idle Apps on Smart Clean" }
    public var autoCleanLabel: String { zh ? "低内存自动释放" : "Auto-Clean on Low RAM" }
    public var autoCleanThresholdLabel: String { zh ? "可用内存低于" : "Trigger Below" }
    public var lowMemoryAlertLabel: String { zh ? "内存压力偏高通知" : "Low Memory Notifications" }
    public var idleAlertLabel: String { zh ? "闲置应用提醒" : "Inactive App Reminders" }
    public var idleThresholdLabel: String { zh ? "闲置判定时长" : "Idle Threshold" }
    public var resetDefaults: String { zh ? "恢复默认设置" : "Reset Defaults" }

    public func menuBarStyleName(_ style: MenuBarStyle) -> String {
        switch style {
        case .miniGaugeAndAvailable: return zh ? "迷你条 + 可用容量" : "Mini Bar + Available"
        case .dualLineStats: return zh ? "双行紧凑 (占用% + 可用)" : "Dual-Line (Used% + Free)"
        case .iconAndAvailable: return zh ? "芯片图标 + 可用容量" : "Chip Icon + Available"
        case .iconAndUsedPercent: return zh ? "芯片图标 + 占用比例" : "Chip Icon + Used %"
        case .usedSlashTotal: return zh ? "已用 / 总容量" : "Used / Total"
        case .iconOnly: return zh ? "仅显示圆环图标" : "Ring Icon Only"
        }
    }

    public func themeName(_ theme: AppTheme) -> String {
        switch theme {
        case .system: return zh ? "跟随系统" : "System"
        case .light: return zh ? "浅色" : "Light"
        case .dark: return zh ? "深色" : "Dark"
        }
    }

    // Notifications
    public var lowMemoryNotifTitle: String { zh ? "MemPulse 内存偏紧" : "MemPulse Low Memory" }
    public func lowMemoryNotifBody(available: String, pressure: Int) -> String {
        zh ? "当前可用内存仅剩 \(available)（压力 \(pressure)%），建议执行智能清理或关闭闲置应用。"
           : "Only \(available) available (pressure \(pressure)%). Consider running Smart Clean or closing idle apps."
    }
    public var idleNotifTitle: String { zh ? "发现闲置内存占用应用" : "Inactive Memory-Heavy App" }
    public func idleNotifBody(name: String, minutes: Int, memory: String) -> String {
        zh ? "「\(name)」已闲置超过 \(minutes) 分钟，占用 \(memory) 内存。"
           : "\"\(name)\" has been idle for over \(minutes)m using \(memory)."
    }

    // Software Updates
    public var sectionUpdates: String { zh ? "版本与自动更新" : "Version & Updates" }
    public var currentVersionLabel: String { zh ? "当前版本" : "Current Version" }
    public var autoCheckUpdatesLabel: String { zh ? "启动时自动检查更新" : "Check Automatically" }
    public var checkForUpdates: String { zh ? "检查更新" : "Check Now" }
    public var checkingUpdates: String { zh ? "正在检查更新..." : "Checking..." }
    public var alreadyUpToDate: String { zh ? "已是最新版本" : "Up to Date" }
    public func newVersionAvailable(_ version: String) -> String {
        zh ? "发现新版本 v\(version)" : "Update v\(version) Available"
    }
    public var oneClickUpdate: String { zh ? "一键更新" : "Update Now" }
    public var downloadingUpdate: String { zh ? "正在下载更新..." : "Downloading..." }
    public var verifyingUpdate: String { zh ? "正在校验 SHA-256 与签名..." : "Verifying checksum & signature..." }
    public var installingUpdate: String { zh ? "正在安装并重启..." : "Installing & Relaunching..." }
    public var viewReleaseNotes: String { zh ? "查看更新日志" : "Release Notes" }
    public var openGitHubRepo: String { zh ? "GitHub 仓库" : "GitHub" }
    public var updateNotConfigured: String { zh ? "未配置 GitHub 仓库更新源" : "GitHub update repository not configured" }
    public var updateNetworkFailed: String { zh ? "检查更新失败" : "Update check failed" }
    public var updateParseFailed: String { zh ? "解析发布信息失败" : "Failed to parse release metadata" }
    public var updateChecksumMismatch: String { zh ? "安装包 SHA-256 校验失败，已终止安装" : "SHA-256 checksum mismatch; aborted" }
    public var updateSignatureInvalid: String { zh ? "更新包签名校验失败，已终止安装" : "Code signature verification failed" }
    public var updateInstallFailed: String { zh ? "更新安装失败" : "Update install failed" }

    // Context menu
    public var openDashboard: String { zh ? "打开主面板 (⌥⌘M)" : "Open Panel (⌥⌘M)" }
    public var topMemoryHogsMenu: String { zh ? "高占用应用快览" : "Top Memory Hogs" }
    public var switchToCompact: String { zh ? "切换为精简模式" : "Switch to Compact Mode" }
    public var switchToDetailed: String { zh ? "切换为完整模式" : "Switch to Detailed Mode" }
}
