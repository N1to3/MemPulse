import Foundation

public enum MemoryPressureLevel: Int, Sendable, Equatable, Codable {
    case normal = 1
    case warning = 2
    case critical = 4

    public init(kernelLevel: Int32) {
        switch kernelLevel {
        case 4...:
            self = .critical
        case 2, 3:
            self = .warning
        default:
            self = .normal
        }
    }
}

public struct SwapUsageInfo: Sendable, Equatable {
    public let totalBytes: UInt64
    public let usedBytes: UInt64
    public let freeBytes: UInt64
    public let isEncrypted: Bool

    public init(totalBytes: UInt64, usedBytes: UInt64, freeBytes: UInt64, isEncrypted: Bool) {
        self.totalBytes = totalBytes
        self.usedBytes = usedBytes
        self.freeBytes = freeBytes
        self.isEncrypted = isEncrypted
    }

    public var usedRatio: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(usedBytes) / Double(totalBytes)))
    }

    public static let empty = SwapUsageInfo(totalBytes: 0, usedBytes: 0, freeBytes: 0, isEncrypted: false)
}

public struct MemorySnapshot: Sendable, Equatable {
    public let timestamp: Date
    public let totalBytes: UInt64

    /// Activity Monitor definition: (internal_page_count - purgeable_count) * pageSize
    public let appBytes: UInt64
    /// Kernel wired memory: wire_count * pageSize
    public let wiredBytes: UInt64
    /// Memory occupied by compressor: compressor_page_count * pageSize
    public let compressedBytes: UInt64
    /// Cached files: (external_page_count + purgeable_count) * pageSize
    public let cachedFilesBytes: UInt64
    /// Strictly free pages: free_count * pageSize
    public let freeBytes: UInt64
    /// Active & inactive counts for deeper diagnostics
    public let activeBytes: UInt64
    public let inactiveBytes: UInt64
    public let purgeableBytes: UInt64
    /// Uncompressed pages stored in compressor (for compression ratio calculation)
    public let storedInCompressorBytes: UInt64

    /// Swap metrics
    public let swap: SwapUsageInfo

    /// Kernel memory pressure state (1 = Normal, 2 = Warning, 4 = Critical)
    public let pressureLevel: MemoryPressureLevel
    /// Kernel memorystatus free percentage (0..100). Pressure percent is (100 - freePercentage).
    public let memoryStatusFreePercent: Int

    public init(
        timestamp: Date,
        totalBytes: UInt64,
        appBytes: UInt64,
        wiredBytes: UInt64,
        compressedBytes: UInt64,
        cachedFilesBytes: UInt64,
        freeBytes: UInt64,
        activeBytes: UInt64,
        inactiveBytes: UInt64,
        purgeableBytes: UInt64,
        storedInCompressorBytes: UInt64,
        swap: SwapUsageInfo,
        pressureLevel: MemoryPressureLevel,
        memoryStatusFreePercent: Int
    ) {
        self.timestamp = timestamp
        self.totalBytes = totalBytes
        self.appBytes = appBytes
        self.wiredBytes = wiredBytes
        self.compressedBytes = compressedBytes
        self.cachedFilesBytes = cachedFilesBytes
        self.freeBytes = freeBytes
        self.activeBytes = activeBytes
        self.inactiveBytes = inactiveBytes
        self.purgeableBytes = purgeableBytes
        self.storedInCompressorBytes = storedInCompressorBytes
        self.swap = swap
        self.pressureLevel = pressureLevel
        self.memoryStatusFreePercent = memoryStatusFreePercent
    }

    /// Activity Monitor "Memory Used" = App + Wired + Compressed
    public var usedBytes: UInt64 {
        min(totalBytes, appBytes &+ wiredBytes &+ compressedBytes)
    }

    /// Immediately available memory = Total - Used (Free + Reclaimable File Cache)
    public var availableBytes: UInt64 {
        totalBytes > usedBytes ? totalBytes - usedBytes : 0
    }

    public var usedRatio: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(usedBytes) / Double(totalBytes)))
    }

    public var availableRatio: Double {
        1.0 - usedRatio
    }

    public var usedPercentage: Int {
        Int((usedRatio * 100.0).rounded())
    }

    public var pressurePercent: Int {
        min(100, max(0, 100 - memoryStatusFreePercent))
    }

    public var compressionRatio: Double? {
        guard compressedBytes > 0, storedInCompressorBytes > compressedBytes else { return nil }
        return Double(storedInCompressorBytes) / Double(compressedBytes)
    }

    /// Physical RAM saved by macOS VM compressor
    public var compressedSavedBytes: UInt64 {
        storedInCompressorBytes > compressedBytes ? (storedInCompressorBytes - compressedBytes) : 0
    }

    /// Estimated cache & purgeable pool reclaimable without terminating apps
    public var reclaimableCacheEstimateBytes: UInt64 {
        cachedFilesBytes
    }

    public var appRatio: Double {
        totalBytes > 0 ? Double(appBytes) / Double(totalBytes) : 0
    }

    public var wiredRatio: Double {
        totalBytes > 0 ? Double(wiredBytes) / Double(totalBytes) : 0
    }

    public var compressedRatio: Double {
        totalBytes > 0 ? Double(compressedBytes) / Double(totalBytes) : 0
    }

    public var cachedRatio: Double {
        totalBytes > 0 ? Double(cachedFilesBytes) / Double(totalBytes) : 0
    }

    public static let placeholder = MemorySnapshot(
        timestamp: Date(),
        totalBytes: 16 * 1024 * 1024 * 1024,
        appBytes: 0,
        wiredBytes: 0,
        compressedBytes: 0,
        cachedFilesBytes: 0,
        freeBytes: 0,
        activeBytes: 0,
        inactiveBytes: 0,
        purgeableBytes: 0,
        storedInCompressorBytes: 0,
        swap: .empty,
        pressureLevel: .normal,
        memoryStatusFreePercent: 100
    )
}

public struct MemoryHistoryPoint: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let usedRatio: Double
    public let pressureRatio: Double
    public let availableBytes: UInt64

    public init(id: UUID = UUID(), timestamp: Date, usedRatio: Double, pressureRatio: Double, availableBytes: UInt64) {
        self.id = id
        self.timestamp = timestamp
        self.usedRatio = usedRatio
        self.pressureRatio = pressureRatio
        self.availableBytes = availableBytes
    }
}

public struct ProcessMemoryItem: Identifiable, Sendable, Equatable {
    public static let protectedProcessNames: Set<String> = [
        "kernel_task", "launchd", "loginwindow", "WindowServer",
        "SystemUIServer", "Dock", "ControlCenter", "WindowManager", "Finder"
    ]
    public static let protectedBundleIDs: Set<String> = [
        "com.apple.loginwindow", "com.apple.dock",
        "com.apple.systemuiserver", "com.apple.controlcenter",
        "com.apple.WindowManager", "com.apple.finder"
    ]

    public let id: Int32
    public let pid: Int32
    public let ppid: Int32
    public let name: String
    public let executablePath: String
    public let memoryBytes: UInt64
    public let bundleIdentifier: String?
    public let appBundlePath: String?
    public let isUserApplication: Bool
    public let isCurrentProcess: Bool

    public var isProtectedSystemProcess: Bool {
        if pid <= 1 || isCurrentProcess { return true }
        if Self.protectedProcessNames.contains(name) { return true }
        if let bid = bundleIdentifier, Self.protectedBundleIDs.contains(bid) { return true }
        if executablePath.hasPrefix("/System/Library/CoreServices/loginwindow") { return true }
        return false
    }

    public init(
        pid: Int32,
        ppid: Int32,
        name: String,
        executablePath: String,
        memoryBytes: UInt64,
        bundleIdentifier: String? = nil,
        appBundlePath: String? = nil,
        isUserApplication: Bool = false,
        isCurrentProcess: Bool = false
    ) {
        self.id = pid
        self.pid = pid
        self.ppid = ppid
        self.name = name
        self.executablePath = executablePath
        self.memoryBytes = memoryBytes
        self.bundleIdentifier = bundleIdentifier
        self.appBundlePath = appBundlePath
        self.isUserApplication = isUserApplication
        self.isCurrentProcess = isCurrentProcess
    }
}

public struct AppMemoryGroup: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let bundleIdentifier: String?
    public let appBundlePath: String?
    public let primaryPid: Int32
    public let childProcesses: [ProcessMemoryItem]
    public let totalMemoryBytes: UInt64
    public let memoryDeltaBytes: Int64
    public let isUserApplication: Bool
    public let isCurrentProcess: Bool

    public init(
        id: String,
        name: String,
        bundleIdentifier: String?,
        appBundlePath: String?,
        primaryPid: Int32,
        childProcesses: [ProcessMemoryItem],
        totalMemoryBytes: UInt64,
        memoryDeltaBytes: Int64 = 0,
        isUserApplication: Bool,
        isCurrentProcess: Bool
    ) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.appBundlePath = appBundlePath
        self.primaryPid = primaryPid
        self.childProcesses = childProcesses
        self.totalMemoryBytes = totalMemoryBytes
        self.memoryDeltaBytes = memoryDeltaBytes
        self.isUserApplication = isUserApplication
        self.isCurrentProcess = isCurrentProcess
    }

    public var processCount: Int {
        childProcesses.count
    }

    /// Flags rapid footprint growth (>= +300 MB over recent window and >= 450 MB total)
    public var isRapidlyGrowing: Bool {
        memoryDeltaBytes >= 300 * 1024 * 1024 && totalMemoryBytes >= 450 * 1024 * 1024
    }

    public var canRestartApp: Bool {
        isUserApplication && !isProtectedSystemProcess && appBundlePath != nil
    }

    public var isProtectedSystemProcess: Bool {
        if primaryPid <= 1 || isCurrentProcess { return true }
        if ProcessMemoryItem.protectedProcessNames.contains(name) { return true }
        if let bid = bundleIdentifier, ProcessMemoryItem.protectedBundleIDs.contains(bid) { return true }
        if let path = appBundlePath, path.hasPrefix("/System/Library/CoreServices/loginwindow") { return true }
        return false
    }

    public func withMemoryDelta(_ delta: Int64) -> AppMemoryGroup {
        AppMemoryGroup(
            id: id,
            name: name,
            bundleIdentifier: bundleIdentifier,
            appBundlePath: appBundlePath,
            primaryPid: primaryPid,
            childProcesses: childProcesses,
            totalMemoryBytes: totalMemoryBytes,
            memoryDeltaBytes: delta,
            isUserApplication: isUserApplication,
            isCurrentProcess: isCurrentProcess
        )
    }
}

public struct IdleAppInfo: Identifiable, Sendable, Equatable {
    public let id: String
    public let pid: Int32
    public let name: String
    public let bundleIdentifier: String
    public let appBundlePath: String?
    public let memoryBytes: UInt64
    public let idleSeconds: TimeInterval
    public let isActive: Bool
    public let isWhitelisted: Bool
    public let isOverThreshold: Bool

    public init(
        id: String,
        pid: Int32,
        name: String,
        bundleIdentifier: String,
        appBundlePath: String?,
        memoryBytes: UInt64,
        idleSeconds: TimeInterval,
        isActive: Bool,
        isWhitelisted: Bool,
        isOverThreshold: Bool
    ) {
        self.id = id
        self.pid = pid
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.appBundlePath = appBundlePath
        self.memoryBytes = memoryBytes
        self.idleSeconds = idleSeconds
        self.isActive = isActive
        self.isWhitelisted = isWhitelisted
        self.isOverThreshold = isOverThreshold
    }
}

public enum MemoryCleanMode: String, Sendable, Equatable {
    case quickRefresh
    case deepPurge
    case smartClean
}

public enum MemoryCleanStage: Sendable, Equatable {
    case preparing
    case quittingIdleApps
    case reclaimingHeap
    case evictingCache
    case purgingKernel
    case verifying
}

public enum MemoryCleanStopReason: Sendable, Equatable {
    case completed
    case cachePlateauReached
    case safetyGuardProtected
    case cancelled
}

public struct MemoryCleanResult: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let mode: MemoryCleanMode
    public let beforeAvailableBytes: UInt64
    public let afterAvailableBytes: UInt64
    public let beforeFreeBytes: UInt64
    public let afterFreeBytes: UInt64
    public let beforeCachedBytes: UInt64
    public let afterCachedBytes: UInt64
    public let beforeCompressedBytes: UInt64
    public let afterCompressedBytes: UInt64
    public let beforePressurePercent: Int
    public let afterPressurePercent: Int
    public let quitIdleAppCount: Int
    public let stopReason: MemoryCleanStopReason
    public let durationSeconds: TimeInterval
    public let timestamp: Date
    public let wasCancelled: Bool
    public let errorMessage: String?

    public init(
        id: UUID = UUID(),
        mode: MemoryCleanMode,
        beforeAvailableBytes: UInt64,
        afterAvailableBytes: UInt64,
        beforeFreeBytes: UInt64,
        afterFreeBytes: UInt64,
        beforeCachedBytes: UInt64 = 0,
        afterCachedBytes: UInt64 = 0,
        beforeCompressedBytes: UInt64 = 0,
        afterCompressedBytes: UInt64 = 0,
        beforePressurePercent: Int = 0,
        afterPressurePercent: Int = 0,
        quitIdleAppCount: Int = 0,
        stopReason: MemoryCleanStopReason = .completed,
        durationSeconds: TimeInterval,
        timestamp: Date = Date(),
        wasCancelled: Bool = false,
        errorMessage: String? = nil
    ) {
        self.id = id
        self.mode = mode
        self.beforeAvailableBytes = beforeAvailableBytes
        self.afterAvailableBytes = afterAvailableBytes
        self.beforeFreeBytes = beforeFreeBytes
        self.afterFreeBytes = afterFreeBytes
        self.beforeCachedBytes = beforeCachedBytes
        self.afterCachedBytes = afterCachedBytes
        self.beforeCompressedBytes = beforeCompressedBytes
        self.afterCompressedBytes = afterCompressedBytes
        self.beforePressurePercent = beforePressurePercent
        self.afterPressurePercent = afterPressurePercent
        self.quitIdleAppCount = quitIdleAppCount
        self.stopReason = wasCancelled ? .cancelled : stopReason
        self.durationSeconds = durationSeconds
        self.timestamp = timestamp
        self.wasCancelled = wasCancelled
        self.errorMessage = errorMessage
    }

    public var reclaimedAvailableBytes: UInt64 {
        afterAvailableBytes > beforeAvailableBytes ? afterAvailableBytes - beforeAvailableBytes : 0
    }

    public var reclaimedFreeBytes: UInt64 {
        afterFreeBytes > beforeFreeBytes ? afterFreeBytes - beforeFreeBytes : 0
    }

    public var flushedCacheBytes: UInt64 {
        beforeCachedBytes > afterCachedBytes ? beforeCachedBytes - afterCachedBytes : 0
    }

    public var pressureDrop: Int {
        max(0, beforePressurePercent - afterPressurePercent)
    }

    /// Best human-meaningful reclaimed metric across available gain, free page gain, and purged stale file cache
    public var reportedReclaimedBytes: UInt64 {
        max(reclaimedAvailableBytes, max(reclaimedFreeBytes, flushedCacheBytes))
    }
}

public enum ByteFormatter {
    public static func format(_ bytes: UInt64, decimals: Int = 2) -> String {
        let kb: Double = 1024.0
        let mb = kb * 1024.0
        let gb = mb * 1024.0
        let val = Double(bytes)

        if val >= gb {
            return String(format: "%.\(decimals)f GB", val / gb)
        } else if val >= mb {
            let mbDecimals = val >= 100 * mb ? 0 : 1
            return String(format: "%.\(mbDecimals)f MB", val / mb)
        } else if val >= kb {
            return String(format: "%.0f KB", val / kb)
        } else {
            return "\(bytes) B"
        }
    }

    public static func formatSignedDelta(_ signedBytes: Int64) -> String {
        let prefix = signedBytes >= 0 ? "+" : "-"
        let magnitude = UInt64(signedBytes >= 0 ? signedBytes : -signedBytes)
        return prefix + format(magnitude, decimals: 1)
    }

    public static func formatCompactMenuBar(_ bytes: UInt64) -> String {
        let gb = Double(bytes) / (1024.0 * 1024.0 * 1024.0)
        if gb >= 10.0 {
            return String(format: "%.1f GB", gb)
        } else if gb >= 1.0 {
            return String(format: "%.2f GB", gb)
        } else {
            let mb = Double(bytes) / (1024.0 * 1024.0)
            return String(format: "%.0f MB", mb)
        }
    }

    public static func formatDuration(_ seconds: TimeInterval, language: AppLanguage) -> String {
        let totalMinutes = Int(seconds / 60)
        if totalMinutes < 1 {
            return language == .chinese ? "刚刚活跃" : "Just now"
        }
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            if language == .chinese {
                return minutes > 0 ? "\(hours)小时\(minutes)分" : "\(hours)小时"
            } else {
                return minutes > 0 ? "\(hours)h \(minutes)m" : "\(hours)h"
            }
        } else {
            return language == .chinese ? "\(minutes) 分钟" : "\(minutes)m"
        }
    }
}
