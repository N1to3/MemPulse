import Foundation
import AppKit
import Darwin

public struct RunningAppMeta: Sendable, Equatable {
    public let pid: Int32
    public let name: String
    public let bundleIdentifier: String?
    public let bundlePath: String?
    public let isRegularApp: Bool
    public let isActive: Bool

    public init(
        pid: Int32,
        name: String,
        bundleIdentifier: String?,
        bundlePath: String?,
        isRegularApp: Bool,
        isActive: Bool
    ) {
        self.pid = pid
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.bundlePath = bundlePath
        self.isRegularApp = isRegularApp
        self.isActive = isActive
    }
}

public struct ProcessSampleResult: Sendable {
    public let processes: [ProcessMemoryItem]
    public let appGroups: [AppMemoryGroup]

    public init(processes: [ProcessMemoryItem], appGroups: [AppMemoryGroup]) {
        self.processes = processes
        self.appGroups = appGroups
    }
}

public struct ProcessMonitor: Sendable {
    public init() {}

    @MainActor
    public static func snapshotRunningApps() -> [RunningAppMeta] {
        NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.processIdentifier > 0, !app.isTerminated else { return nil }
            let name = app.localizedName ?? app.bundleURL?.deletingPathExtension().lastPathComponent ?? "App"
            return RunningAppMeta(
                pid: app.processIdentifier,
                name: name,
                bundleIdentifier: app.bundleIdentifier,
                bundlePath: app.bundleURL?.path,
                isRegularApp: app.activationPolicy == .regular,
                isActive: app.isActive
            )
        }
    }

    public func sampleProcesses(runningApps: [RunningAppMeta]) -> ProcessSampleResult {
        let currentPid = ProcessInfo.processInfo.processIdentifier
        let pids = listAllPIDs()

        let appsByPid: [Int32: RunningAppMeta] = Dictionary(
            runningApps.map { ($0.pid, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        // Sort bundle paths shortest-first so outer .app bundles win over nested Helper.app bundles
        let regularAppsWithBundle: [RunningAppMeta] = runningApps
            .filter { $0.bundlePath != nil && $0.isRegularApp }
            .sorted { ($0.bundlePath?.count ?? 0) < ($1.bundlePath?.count ?? 0) }

        let allAppsWithBundle: [RunningAppMeta] = runningApps
            .filter { $0.bundlePath != nil }
            .sorted { ($0.bundlePath?.count ?? 0) < ($1.bundlePath?.count ?? 0) }

        var rawItems: [ProcessMemoryItem] = []
        rawItems.reserveCapacity(min(pids.count, 512))
        var ppidMap: [Int32: Int32] = [:]
        ppidMap.reserveCapacity(pids.count)

        for pid in pids where pid > 0 {
            let bsdInfo = readBSDInfo(pid: pid)
            let ppid = bsdInfo.map { Int32($0.pbi_ppid) } ?? 0
            ppidMap[pid] = ppid

            let memBytes = readPhysicalFootprint(pid: pid)
            let directApp = appsByPid[pid]

            // Skip processes with 0 readable memory unless they are a tracked regular GUI app
            if memBytes == 0 && (directApp == nil || directApp?.isRegularApp == false) {
                continue
            }

            let execPath = readExecutablePath(pid: pid)
            let fallbackName = bsdInfo.map { extractCommName(from: $0) } ?? "PID \(pid)"
            let pathBasename = execPath.isEmpty ? nil : URL(fileURLWithPath: execPath).lastPathComponent
            let displayName = directApp?.name ?? pathBasename ?? fallbackName

            let item = ProcessMemoryItem(
                pid: pid,
                ppid: ppid,
                name: displayName,
                executablePath: execPath,
                memoryBytes: memBytes,
                bundleIdentifier: directApp?.bundleIdentifier,
                appBundlePath: directApp?.bundlePath,
                isUserApplication: directApp?.isRegularApp ?? false,
                isCurrentProcess: pid == currentPid
            )
            rawItems.append(item)
        }

        let grouped = Self.groupProcesses(
            rawItems,
            appsByPid: appsByPid,
            regularAppsWithBundle: regularAppsWithBundle,
            allAppsWithBundle: allAppsWithBundle,
            ppidMap: ppidMap,
            currentPid: currentPid
        )

        let sortedProcesses = rawItems
            .filter { $0.memoryBytes >= 1024 * 1024 || $0.isUserApplication }
            .sorted { $0.memoryBytes > $1.memoryBytes }

        return ProcessSampleResult(
            processes: Array(sortedProcesses.prefix(120)),
            appGroups: Array(grouped.prefix(80))
        )
    }

    public static func groupProcesses(
        _ items: [ProcessMemoryItem],
        appsByPid: [Int32: RunningAppMeta],
        regularAppsWithBundle: [RunningAppMeta],
        allAppsWithBundle: [RunningAppMeta],
        ppidMap: [Int32: Int32],
        currentPid: Int32
    ) -> [AppMemoryGroup] {
        struct GroupBucket {
            var key: String
            var name: String
            var bundleIdentifier: String?
            var appBundlePath: String?
            var primaryPid: Int32
            var isUserApplication: Bool
            var isCurrentProcess: Bool
            var children: [ProcessMemoryItem]
            var totalBytes: UInt64
        }

        var buckets: [String: GroupBucket] = [:]

        func resolveOwnerApp(for item: ProcessMemoryItem) -> RunningAppMeta? {
            // 1. Direct PID match (prefer regular app; if accessory helper inside a regular app bundle, roll up!)
            if let direct = appsByPid[item.pid], direct.isRegularApp {
                return direct
            }

            // 2. Executable path inside a regular .app bundle (handles Chrome/Electron/VSCode helpers reparented to launchd)
            if !item.executablePath.isEmpty {
                for app in regularAppsWithBundle {
                    if let path = app.bundlePath,
                       item.executablePath == path || item.executablePath.hasPrefix(path + "/") {
                        return app
                    }
                }
            }

            // 3. Walk parent PID chain up to 8 levels to find an owning regular app
            var cursor = item.ppid
            var hops = 0
            while cursor > 1 && hops < 8 {
                if let parentApp = appsByPid[cursor], parentApp.isRegularApp {
                    return parentApp
                }
                guard let next = ppidMap[cursor], next != cursor else { break }
                cursor = next
                hops += 1
            }

            // 4. Fallback to direct non-regular app (e.g., menu bar helper app like MemPulse)
            if let direct = appsByPid[item.pid] {
                return direct
            }

            // 5. Fallback to any non-regular .app bundle path match
            if !item.executablePath.isEmpty {
                for app in allAppsWithBundle {
                    if let path = app.bundlePath,
                       item.executablePath == path || item.executablePath.hasPrefix(path + "/") {
                        return app
                    }
                }
            }

            return nil
        }

        for item in items {
            if let owner = resolveOwnerApp(for: item) {
                let key = owner.bundlePath ?? owner.bundleIdentifier ?? "app-\(owner.pid)"
                if var bucket = buckets[key] {
                    bucket.children.append(item)
                    bucket.totalBytes &+= item.memoryBytes
                    if item.pid == owner.pid {
                        bucket.primaryPid = owner.pid
                    }
                    if item.isCurrentProcess {
                        bucket.isCurrentProcess = true
                    }
                    buckets[key] = bucket
                } else {
                    buckets[key] = GroupBucket(
                        key: key,
                        name: owner.name,
                        bundleIdentifier: owner.bundleIdentifier,
                        appBundlePath: owner.bundlePath,
                        primaryPid: owner.pid,
                        isUserApplication: owner.isRegularApp,
                        isCurrentProcess: owner.pid == currentPid || item.isCurrentProcess,
                        children: [item],
                        totalBytes: item.memoryBytes
                    )
                }
            } else {
                // Standalone CLI / daemon process (e.g., node, python, ollama, swift-frontend)
                guard item.memoryBytes >= 5 * 1024 * 1024 else { continue }
                let key = "proc-\(item.pid)"
                buckets[key] = GroupBucket(
                    key: key,
                    name: item.name,
                    bundleIdentifier: item.bundleIdentifier,
                    appBundlePath: item.appBundlePath,
                    primaryPid: item.pid,
                    isUserApplication: false,
                    isCurrentProcess: item.isCurrentProcess,
                    children: [item],
                    totalBytes: item.memoryBytes
                )
            }
        }

        return buckets.values
            .map { bucket in
                let sortedChildren = bucket.children.sorted { $0.memoryBytes > $1.memoryBytes }
                return AppMemoryGroup(
                    id: bucket.key,
                    name: bucket.name,
                    bundleIdentifier: bucket.bundleIdentifier,
                    appBundlePath: bucket.appBundlePath,
                    primaryPid: bucket.primaryPid,
                    childProcesses: sortedChildren,
                    totalMemoryBytes: bucket.totalBytes,
                    isUserApplication: bucket.isUserApplication,
                    isCurrentProcess: bucket.isCurrentProcess
                )
            }
            .sorted { $0.totalMemoryBytes > $1.totalMemoryBytes }
    }

    private func listAllPIDs() -> [pid_t] {
        let estimatedCount = proc_listallpids(nil, 0)
        guard estimatedCount > 0 else { return [] }
        let capacity = Int(estimatedCount) + 64
        var pids = [pid_t](repeating: 0, count: capacity)
        let bufferSize = Int32(capacity * MemoryLayout<pid_t>.stride)
        let actualCount = proc_listallpids(&pids, bufferSize)
        guard actualCount > 0 else { return [] }
        return Array(pids.prefix(Int(actualCount)))
    }

    private func readPhysicalFootprint(pid: Int32) -> UInt64 {
        var rusage = rusage_info_v4()
        let ret = withUnsafeMutablePointer(to: &rusage) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { rebound in
                proc_pid_rusage(pid, RUSAGE_INFO_V4, rebound)
            }
        }
        if ret == 0 && rusage.ri_phys_footprint > 0 {
            return rusage.ri_phys_footprint
        }

        // Fallback to resident size via proc_pidinfo
        var taskInfo = proc_taskinfo()
        let taskSize = Int32(MemoryLayout<proc_taskinfo>.stride)
        let readBytes = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &taskInfo, taskSize)
        if readBytes == taskSize {
            return taskInfo.pti_resident_size
        }
        return 0
    }

    private func readBSDInfo(pid: Int32) -> proc_bsdinfo? {
        var bsdInfo = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
        let readBytes = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsdInfo, size)
        guard readBytes == size else { return nil }
        return bsdInfo
    }

    private func readExecutablePath(pid: Int32) -> String {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        let len = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard len > 0 else { return "" }
        return String(cString: buffer)
    }

    private func extractCommName(from bsdInfo: proc_bsdinfo) -> String {
        var nameTuple = bsdInfo.pbi_name
        let name = withUnsafePointer(to: &nameTuple) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN) * 2) { cStr in
                String(cString: cStr)
            }
        }
        if !name.isEmpty { return name }

        var commTuple = bsdInfo.pbi_comm
        return withUnsafePointer(to: &commTuple) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN)) { cStr in
                String(cString: cStr)
            }
        }
    }
}

@MainActor
public final class AppIconCache {
    public static let shared = AppIconCache()
    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 150
    }

    public func icon(forAppBundlePath path: String?) -> NSImage {
        if let path = path, !path.isEmpty {
            let key = path as NSString
            if let cached = cache.object(forKey: key) {
                return cached
            }
            let rawIcon = NSWorkspace.shared.icon(forFile: path)
            // Rasterize down to crisp 24pt (@2x = 48px) single-rep image to keep RAM footprint tiny
            let targetSize = NSSize(width: 24, height: 24)
            let small = NSImage(size: targetSize, flipped: false) { rect in
                NSGraphicsContext.current?.imageInterpolation = .high
                rawIcon.draw(in: rect)
                return true
            }
            cache.setObject(small, forKey: key)
            return small
        }

        let fallbackKey = "__terminal_fallback__" as NSString
        if let cached = cache.object(forKey: fallbackKey) {
            return cached
        }
        let image = NSImage(systemSymbolName: "terminal.fill", accessibilityDescription: nil)
            ?? NSWorkspace.shared.icon(forFile: "/bin/zsh")
        cache.setObject(image, forKey: fallbackKey)
        return image
    }
}
