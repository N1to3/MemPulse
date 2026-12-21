import Foundation

public enum MemoryAdviceSeverity: Sendable, Equatable {
    case info
    case opportunity
    case warning
    case critical
}

public enum MemoryAdviceAction: Sendable, Equatable {
    case smartClean
    case quitIdleApps
    case restartApp(pid: Int32, name: String, bundlePath: String)
    case inspectProcess(name: String)
}

public struct MemoryAdvice: Identifiable, Sendable, Equatable {
    public let id: String
    public let severity: MemoryAdviceSeverity
    public let icon: String
    public let title: String
    public let subtitle: String
    public let actionTitle: String?
    public let action: MemoryAdviceAction?

    public init(
        id: String,
        severity: MemoryAdviceSeverity,
        icon: String,
        title: String,
        subtitle: String,
        actionTitle: String? = nil,
        action: MemoryAdviceAction? = nil
    ) {
        self.id = id
        self.severity = severity
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.actionTitle = actionTitle
        self.action = action
    }
}

public enum MemoryAdvisor {
    /// Evaluates current system snapshot, app growth deltas, and idle footprints to return the single highest-value actionable advice.
    public static func evaluate(
        snapshot: MemorySnapshot,
        appGroups: [AppMemoryGroup],
        flaggedIdleApps: [IdleAppInfo],
        language: AppLanguage
    ) -> MemoryAdvice? {
        guard snapshot.totalBytes > 0 else { return nil }
        let zh = language == .chinese
        let gb: UInt64 = 1024 * 1024 * 1024
        let mb: UInt64 = 1024 * 1024

        // 1. Critical / Warning Kernel Pressure
        if snapshot.pressureLevel == .critical || snapshot.pressureLevel == .warning {
            let isCrit = snapshot.pressureLevel == .critical
            if snapshot.cachedFilesBytes >= 900 * mb {
                let cacheStr = ByteFormatter.format(snapshot.cachedFilesBytes, decimals: 1)
                return MemoryAdvice(
                    id: "pressure-clean-\(snapshot.pressureLevel.rawValue)",
                    severity: isCrit ? .critical : .warning,
                    icon: "exclamationmark.triangle.fill",
                    title: zh ? "系统内存压力偏高（\(snapshot.pressurePercent)%）" : "Elevated Memory Pressure (\(snapshot.pressurePercent)%)",
                    subtitle: zh ? "检测到 \(cacheStr) 文件缓存可立即安全回收" : "\(cacheStr) of file cache can be safely reclaimed now",
                    actionTitle: zh ? "一键清理" : "Clean Now",
                    action: .smartClean
                )
            } else if let topHog = appGroups.first(where: { !$0.isProtectedSystemProcess }) {
                let hogMem = ByteFormatter.format(topHog.totalMemoryBytes, decimals: 1)
                return MemoryAdvice(
                    id: "pressure-app-\(topHog.id)",
                    severity: isCrit ? .critical : .warning,
                    icon: "flame.fill",
                    title: zh ? "应用内存占用达 \(snapshot.usedPercentage)%（缓存余量小）" : "App RAM at \(snapshot.usedPercentage)% (Low Cache Pool)",
                    subtitle: zh ? "「\(topHog.name)」占用 \(hogMem)，关闭或重启高占用应用比清缓存更有效" : "\"\(topHog.name)\" uses \(hogMem); closing heavy apps helps more than cache purge",
                    actionTitle: topHog.canRestartApp ? (zh ? "重启应用" : "Restart") : nil,
                    action: topHog.canRestartApp ? .restartApp(pid: topHog.primaryPid, name: topHog.name, bundlePath: topHog.appBundlePath!) : nil
                )
            }
        }

        // 2. Rapid App Footprint Growth (Memory Leak / Bloat Detector)
        if let growing = appGroups.first(where: { $0.isRapidlyGrowing && !$0.isProtectedSystemProcess }) {
            let deltaStr = ByteFormatter.formatSignedDelta(growing.memoryDeltaBytes)
            let totalStr = ByteFormatter.format(growing.totalMemoryBytes, decimals: 1)
            return MemoryAdvice(
                id: "growth-\(growing.id)",
                severity: .warning,
                icon: "chart.line.uptrend.xyaxis",
                title: zh ? "「\(growing.name)」近期内存暴涨 \(deltaStr)" : "\"\(growing.name)\" Grew \(deltaStr) Recently",
                subtitle: zh ? "当前总占用 \(totalStr)，若持续增长可一键重启释放膨胀内存" : "Currently using \(totalStr); restart to release bloated footprint",
                actionTitle: growing.canRestartApp ? (zh ? "重启释放" : "Restart") : nil,
                action: growing.canRestartApp ? .restartApp(pid: growing.primaryPid, name: growing.name, bundlePath: growing.appBundlePath!) : nil
            )
        }

        // 3. Long-Idle Memory-Heavy Apps Opportunity
        let idleBytes = flaggedIdleApps.reduce(0) { $0 &+ $1.memoryBytes }
        if !flaggedIdleApps.isEmpty && idleBytes >= 500 * mb {
            let idleStr = ByteFormatter.format(idleBytes, decimals: 1)
            return MemoryAdvice(
                id: "idle-opportunity",
                severity: .opportunity,
                icon: "moon.zzz.fill",
                title: zh ? "\(flaggedIdleApps.count) 个闲置应用占用 \(idleStr)" : "\(flaggedIdleApps.count) Idle Apps Using \(idleStr)",
                subtitle: zh ? "退出长期未使用的后台应用可直接归还物理内存" : "Quit long-inactive apps to directly free physical RAM",
                actionTitle: zh ? "退出闲置" : "Quit Idle",
                action: .quitIdleApps
            )
        }

        // 4. High Swap Usage Notice
        if snapshot.swap.usedBytes >= UInt64(1.5 * Double(gb)) {
            let swapStr = ByteFormatter.format(snapshot.swap.usedBytes, decimals: 2)
            return MemoryAdvice(
                id: "high-swap",
                severity: .opportunity,
                icon: "arrow.left.arrow.right.circle.fill",
                title: zh ? "SSD 交换空间已使用 \(swapStr)" : "SSD Swap Usage at \(swapStr)",
                subtitle: zh ? "清理陈旧缓存或关闭闲置应用有助于减少后续磁盘交换" : "Reclaiming stale cache or idle apps helps reduce SSD paging",
                actionTitle: zh ? "智能整理" : "Optimize",
                action: .smartClean
            )
        }

        // 5. Large Stale File Cache Pool when strictly Free RAM is tight
        if snapshot.cachedFilesBytes >= 3 * gb && snapshot.freeBytes < snapshot.totalBytes / 12 {
            let cacheStr = ByteFormatter.format(snapshot.cachedFilesBytes, decimals: 1)
            let freeStr = ByteFormatter.format(snapshot.freeBytes, decimals: 0)
            return MemoryAdvice(
                id: "large-cache-pool",
                severity: .info,
                icon: "sparkles",
                title: zh ? "完全空闲仅 \(freeStr)，文件缓存达 \(cacheStr)" : "Free RAM \(freeStr) with \(cacheStr) File Cache",
                subtitle: zh ? "运行大型软件或游戏前可预先清理缓存腾出连续空闲页" : "Pre-purge file cache before launching pro apps or games",
                actionTitle: zh ? "预先清理" : "Pre-Clean",
                action: .smartClean
            )
        }

        return nil
    }
}

public enum MemoryDiagnosticReportBuilder {
    /// Generates a clean, privacy-redacted Markdown diagnostic report suitable for sharing or troubleshooting.
    public static func buildMarkdownReport(
        snapshot: MemorySnapshot,
        appGroups: [AppMemoryGroup],
        flaggedIdleApps: [IdleAppInfo],
        lastClean: MemoryCleanResult?,
        version: String,
        language: AppLanguage
    ) -> String {
        let zh = language == .chinese
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let ts = formatter.string(from: snapshot.timestamp)

        let total = ByteFormatter.format(snapshot.totalBytes, decimals: 2)
        let avail = ByteFormatter.format(snapshot.availableBytes, decimals: 2)
        let used = ByteFormatter.format(snapshot.usedBytes, decimals: 2)
        let free = ByteFormatter.format(snapshot.freeBytes, decimals: 2)
        let app = ByteFormatter.format(snapshot.appBytes, decimals: 2)
        let wired = ByteFormatter.format(snapshot.wiredBytes, decimals: 2)
        let comp = ByteFormatter.format(snapshot.compressedBytes, decimals: 2)
        let compRatio = snapshot.compressionRatio.map { String(format: " (%.1fx)", $0) } ?? ""
        let cache = ByteFormatter.format(snapshot.cachedFilesBytes, decimals: 2)
        let swapUsed = ByteFormatter.format(snapshot.swap.usedBytes, decimals: 2)
        let swapTotal = ByteFormatter.format(snapshot.swap.totalBytes, decimals: 2)

        var lines: [String] = []
        lines.append("### MemPulse v\(version) — " + (zh ? "内存诊断快照" : "Memory Diagnostic Snapshot"))
        lines.append("- **\(zh ? "采样时间" : "Timestamp")**: `\(ts)`")
        lines.append("- **\(zh ? "物理总内存" : "Physical RAM")**: `\(total)`")
        lines.append("- **\(zh ? "可用 / 已用" : "Available / Used")**: `\(avail)` / `\(used)` (`\(snapshot.usedPercentage)%`)")
        lines.append("- **\(zh ? "内核压力" : "Kernel Pressure")**: `\(snapshot.pressurePercent)%` (`\(L10n(language).pressureTitle(snapshot.pressureLevel))`)")
        lines.append("- **\(zh ? "细分构成" : "Breakdown")**: App `\(app)` · Wired `\(wired)` · Compressed `\(comp)\(compRatio)` · Cache `\(cache)` · Free `\(free)`")
        lines.append("- **\(zh ? "交换空间" : "Swap")**: `\(swapUsed)` / `\(swapTotal)`")

        if let lastClean, !lastClean.wasCancelled, lastClean.errorMessage == nil {
            let reclaimed = ByteFormatter.format(lastClean.reportedReclaimedBytes, decimals: 2)
            lines.append("- **\(zh ? "最近一次清理" : "Last Clean")**: `\(L10n(language).cleanModeShortName(lastClean.mode))` → `\(reclaimed)` (`\(String(format: "%.1fs", lastClean.durationSeconds))`)")
        }

        if !flaggedIdleApps.isEmpty {
            let idleSum = ByteFormatter.format(flaggedIdleApps.reduce(0) { $0 &+ $1.memoryBytes }, decimals: 1)
            lines.append("- **\(zh ? "长期闲置应用" : "Flagged Idle Apps")**: `\(flaggedIdleApps.count)` (`\(idleSum)`)")
        }

        lines.append("")
        lines.append("#### " + (zh ? "Top 8 内存占用应用" : "Top 8 Memory Consumers"))
        for (idx, group) in appGroups.prefix(8).enumerated() {
            let mem = ByteFormatter.format(group.totalMemoryBytes, decimals: 1)
            let procs = group.processCount > 1 ? " (\(group.processCount) procs)" : ""
            let delta = abs(group.memoryDeltaBytes) >= 32 * 1024 * 1024
                ? " [Δ \(ByteFormatter.formatSignedDelta(group.memoryDeltaBytes))]"
                : ""
            let safeName = redactPersonalPathTokens(in: group.name)
            lines.append("\(idx + 1). **\(safeName)**\(procs) — `\(mem)`\(delta)")
        }

        return lines.joined(separator: "\n")
    }

    public static func redactPersonalPathTokens(in text: String) -> String {
        var result = text
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if !home.isEmpty {
            result = result.replacingOccurrences(of: home, with: "~")
        }
        let user = NSUserName()
        if user.count >= 3 {
            let userPrefix = "/" + "Users/" + user
            result = result.replacingOccurrences(of: userPrefix, with: "~")
        }
        return result
    }
}
