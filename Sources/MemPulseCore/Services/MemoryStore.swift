import Foundation
import AppKit
import Combine

@MainActor
public final class MemoryStore: ObservableObject {
    public let settings: AppSettings
    public let updateManager: UpdateManager

    @Published public private(set) var snapshot: MemorySnapshot = .placeholder
    @Published public private(set) var history: [MemoryHistoryPoint] = []
    @Published public private(set) var appGroups: [AppMemoryGroup] = []
    @Published public private(set) var processes: [ProcessMemoryItem] = []
    @Published public private(set) var idleApps: [IdleAppInfo] = []
    @Published public private(set) var currentAdvice: MemoryAdvice?
    @Published public private(set) var dismissedAdviceID: String?

    @Published public private(set) var isCleaning: Bool = false
    @Published public private(set) var cleaningMode: MemoryCleanMode?
    @Published public private(set) var cleanStage: MemoryCleanStage = .preparing
    @Published public private(set) var cleanProgress: Double = 0
    @Published public private(set) var lastCleanResult: MemoryCleanResult?
    @Published public private(set) var isCleanSummaryVisible: Bool = false
    @Published public private(set) var cleanHistory: [MemoryCleanResult] = []
    @Published public private(set) var sessionTotalReclaimedBytes: UInt64 = 0
    @Published public private(set) var sessionCleanCount: Int = 0

    @Published public private(set) var isPasswordlessDeepPurgeEnabled: Bool = false
    @Published public private(set) var isUpdatingDeepPurgeAuth: Bool = false
    @Published public var toastMessage: String?

    private let telemetry: MemoryTelemetry
    private let processMonitor: ProcessMonitor
    private let cleaner: MemoryCleaner
    private let idleTracker: IdleAppTracker

    private var pollingTask: Task<Void, Never>?
    private var cleanTask: Task<Void, Never>?
    private var toastDismissTask: Task<Void, Never>?
    private var cancellables: Set<AnyCancellable> = []

    private var lastAutoCleanDate: Date?
    private let maxHistoryPoints = 60
    private var sampleTick: Int = 0
    private var lastProcessSampleDate: Date?

    /// Rolling 6-minute footprint history per app group ID for rapid growth / leak detection
    private var appFootprintTimeline: [String: [(timestamp: Date, bytes: UInt64)]] = [:]
    private var lastTimelineRecordDate: Date?

    /// Whether either the Popover or Standalone Window is currently visible (and not minimized)
    public var isUIVisible: Bool = false {
        didSet {
            if isUIVisible && !oldValue {
                refreshNow()
            }
        }
    }

    /// Callback invoked on main actor after each snapshot update (used to refresh NSStatusItem)
    public var onSnapshotUpdated: ((MemorySnapshot) -> Void)?

    public init(
        settings: AppSettings? = nil,
        telemetry: MemoryTelemetry = MemoryTelemetry(),
        processMonitor: ProcessMonitor = ProcessMonitor(),
        cleaner: MemoryCleaner? = nil,
        idleTracker: IdleAppTracker? = nil,
        updateManager: UpdateManager? = nil
    ) {
        let resolvedSettings = settings ?? AppSettings()
        let resolvedUpdater = updateManager ?? UpdateManager()
        self.settings = resolvedSettings
        self.updateManager = resolvedUpdater
        self.telemetry = telemetry
        self.processMonitor = processMonitor
        self.cleaner = cleaner ?? MemoryCleaner(telemetry: telemetry)
        self.idleTracker = idleTracker ?? IdleAppTracker()
        self.isPasswordlessDeepPurgeEnabled = DeepPurgeAuthManager.isPasswordlessConfigured()

        resolvedSettings.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        resolvedUpdater.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        resolvedSettings.$refreshInterval
            .dropFirst()
            .sink { [weak self] _ in
                self?.restartPolling()
            }
            .store(in: &cancellables)

        resolvedSettings.$idleWhitelist
            .dropFirst()
            .sink { [weak self] _ in
                self?.recomputeIdleAppsOnly()
            }
            .store(in: &cancellables)

        resolvedSettings.$idleThresholdMinutes
            .dropFirst()
            .sink { [weak self] _ in
                self?.recomputeIdleAppsOnly()
            }
            .store(in: &cancellables)

        resolvedSettings.$language
            .dropFirst()
            .sink { [weak self] newLang in
                guard let self else { return }
                self.recomputeAdvice(language: newLang)
            }
            .store(in: &cancellables)
    }

    deinit {
        pollingTask?.cancel()
        cleanTask?.cancel()
        toastDismissTask?.cancel()
    }

    public var flaggedIdleApps: [IdleAppInfo] {
        idleApps.filter { $0.isOverThreshold }
    }

    public var flaggedIdleMemoryBytes: UInt64 {
        flaggedIdleApps.reduce(0) { $0 &+ $1.memoryBytes }
    }

    public var visibleAdvice: MemoryAdvice? {
        guard let advice = currentAdvice else { return nil }
        if advice.id == dismissedAdviceID && advice.severity != .critical {
            return nil
        }
        return advice
    }

    public func dismissCurrentAdvice() {
        dismissedAdviceID = currentAdvice?.id
    }

    public func dismissCleanSummary() {
        isCleanSummaryVisible = false
    }

    public func startMonitoring() {
        guard pollingTask == nil else { return }
        updateManager.scheduleBackgroundCheckIfDue(enabled: settings.autoCheckUpdates)
        pollingTask = Task { [weak self] in
            guard let self else { return }
            await self.performSample(includeProcesses: true)
            while !Task.isCancelled {
                let intervalNs = UInt64(max(0.5, self.settings.refreshInterval) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: intervalNs)
                if Task.isCancelled { break }
                let now = Date()
                let backgroundProcessDue = self.lastProcessSampleDate.map { now.timeIntervalSince($0) >= 25 } ?? true
                let shouldSampleProcesses = self.isUIVisible || backgroundProcessDue
                await self.performSample(includeProcesses: shouldSampleProcesses)
            }
        }
    }

    public func stopMonitoring() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    private func restartPolling() {
        guard pollingTask != nil else { return }
        stopMonitoring()
        startMonitoring()
    }

    public func refreshNow() {
        Task {
            await performSample(includeProcesses: true)
        }
    }

    /// Loads synthetic demonstration data for clean documentation screenshots (zero real user process leakage).
    public func loadSyntheticDemoData() {
        let now = Date()
        let gb: UInt64 = 1024 * 1024 * 1024
        let mb: UInt64 = 1024 * 1024

        self.snapshot = MemorySnapshot(
            timestamp: now,
            totalBytes: 16 * gb,
            appBytes: 4_860 * mb,
            wiredBytes: 2_980 * mb,
            compressedBytes: 2_190 * mb,
            cachedFilesBytes: 3_620 * mb,
            freeBytes: 2_350 * mb,
            activeBytes: 4_200 * mb,
            inactiveBytes: 2_100 * mb,
            purgeableBytes: 420 * mb,
            storedInCompressorBytes: 4_820 * mb,
            swap: SwapUsageInfo(totalBytes: 4 * gb, usedBytes: 1_480 * mb, freeBytes: 2_616 * mb, isEncrypted: true),
            pressureLevel: .normal,
            memoryStatusFreePercent: 68
        )

        let curve: [Double] = [0.54, 0.56, 0.58, 0.61, 0.64, 0.63, 0.60, 0.62, 0.65, 0.63, 0.61, 0.62]
        let press: [Double] = [0.24, 0.26, 0.29, 0.32, 0.35, 0.34, 0.30, 0.31, 0.34, 0.33, 0.31, 0.32]
        var demoHistory: [MemoryHistoryPoint] = []
        demoHistory.reserveCapacity(curve.count)
        let totalDouble = Double(16 * gb)
        for idx in 0..<curve.count {
            let usedRatio = curve[idx]
            let pressureRatio = press[idx]
            let offsetSeconds = Double(idx - curve.count) * 10.0
            let avail = UInt64((1.0 - usedRatio) * totalDouble)
            demoHistory.append(
                MemoryHistoryPoint(
                    timestamp: now.addingTimeInterval(offsetSeconds),
                    usedRatio: usedRatio,
                    pressureRatio: pressureRatio,
                    availableBytes: avail
                )
            )
        }
        self.history = demoHistory

        struct DemoAppSpec {
            let name: String
            let bundleID: String
            let path: String
            let pid: Int32
            let processCount: Int
            let memoryBytes: UInt64
            let deltaBytes: Int64
        }

        let demoSpecs: [DemoAppSpec] = [
            DemoAppSpec(name: "Google Chrome", bundleID: "com.google.Chrome", path: "/Applications/Google Chrome.app", pid: 1024, processCount: 24, memoryBytes: 2_860 * mb, deltaBytes: Int64(380 * mb)),
            DemoAppSpec(name: "Xcode", bundleID: "com.apple.dt.Xcode", path: "/Applications/Xcode.app", pid: 2048, processCount: 8, memoryBytes: 1_940 * mb, deltaBytes: 0),
            DemoAppSpec(name: "Safari", bundleID: "com.apple.Safari", path: "/Applications/Safari.app", pid: 3072, processCount: 11, memoryBytes: 1_120 * mb, deltaBytes: 0),
            DemoAppSpec(name: "Docker Desktop", bundleID: "com.docker.docker", path: "/Applications/Docker.app", pid: 4096, processCount: 6, memoryBytes: 840 * mb, deltaBytes: 0),
            DemoAppSpec(name: "Music", bundleID: "com.apple.Music", path: "/System/Applications/Music.app", pid: 5120, processCount: 2, memoryBytes: 310 * mb, deltaBytes: 0)
        ]

        var groups: [AppMemoryGroup] = []
        var allProcs: [ProcessMemoryItem] = []
        for spec in demoSpecs {
            let perProcMem = spec.memoryBytes / UInt64(max(1, spec.processCount))
            var children: [ProcessMemoryItem] = []
            for i in 0..<spec.processCount {
                let procName = i == 0 ? spec.name : "\(spec.name) Helper"
                let child = ProcessMemoryItem(
                    pid: spec.pid + Int32(i),
                    ppid: i == 0 ? 1 : spec.pid,
                    name: procName,
                    executablePath: spec.path,
                    memoryBytes: perProcMem,
                    bundleIdentifier: spec.bundleID,
                    appBundlePath: spec.path,
                    isUserApplication: true
                )
                children.append(child)
                allProcs.append(child)
            }
            groups.append(
                AppMemoryGroup(
                    id: spec.bundleID,
                    name: spec.name,
                    bundleIdentifier: spec.bundleID,
                    appBundlePath: spec.path,
                    primaryPid: spec.pid,
                    childProcesses: children,
                    totalMemoryBytes: spec.memoryBytes,
                    memoryDeltaBytes: spec.deltaBytes,
                    isUserApplication: true,
                    isCurrentProcess: false
                )
            )
        }
        self.appGroups = groups
        self.processes = allProcs
        self.recomputeAdvice(language: settings.language)
    }

    public func performSample(includeProcesses: Bool) async {
        sampleTick += 1
        let telemetry = self.telemetry
        let processMonitor = self.processMonitor
        let runningApps = ProcessMonitor.snapshotRunningApps()

        let (snap, procResult) = await Task.detached(priority: .utility) {
            let snapshot = telemetry.readSnapshot()
            let procs = includeProcesses ? processMonitor.sampleProcesses(runningApps: runningApps) : nil
            return (snapshot, procs)
        }.value

        self.snapshot = snap
        let point = MemoryHistoryPoint(
            timestamp: snap.timestamp,
            usedRatio: snap.usedRatio,
            pressureRatio: Double(snap.pressurePercent) / 100.0,
            availableBytes: snap.availableBytes
        )
        history.append(point)
        if history.count > maxHistoryPoints {
            history.removeFirst(history.count - maxHistoryPoints)
        }

        if let procResult {
            let annotatedGroups = annotateGroupsWithGrowthDelta(procResult.appGroups, now: snap.timestamp)
            self.appGroups = annotatedGroups
            self.processes = procResult.processes
            self.lastProcessSampleDate = snap.timestamp
        }

        let updatedIdle = idleTracker.computeIdleApps(
            runningApps: runningApps,
            appGroups: self.appGroups,
            whitelist: settings.idleWhitelist,
            thresholdMinutes: settings.idleThresholdMinutes,
            now: snap.timestamp
        )
        self.idleApps = updatedIdle
        recomputeAdvice(language: settings.language)

        onSnapshotUpdated?(snap)

        evaluateAutomationAndAlerts(snapshot: snap, idleApps: updatedIdle)
    }

    private func annotateGroupsWithGrowthDelta(_ groups: [AppMemoryGroup], now: Date) -> [AppMemoryGroup] {
        let shouldAppendPoint = lastTimelineRecordDate.map { now.timeIntervalSince($0) >= 12 } ?? true
        let horizonSeconds: TimeInterval = 360 // 6-minute rolling window

        if shouldAppendPoint {
            lastTimelineRecordDate = now
            var activeKeys: Set<String> = []
            for g in groups.prefix(50) {
                activeKeys.insert(g.id)
                var series = appFootprintTimeline[g.id] ?? []
                series.append((timestamp: now, bytes: g.totalMemoryBytes))
                series.removeAll { now.timeIntervalSince($0.timestamp) > horizonSeconds }
                appFootprintTimeline[g.id] = series
            }
            // Prune terminated groups so dictionary stays tiny
            if appFootprintTimeline.count > 90 {
                for key in appFootprintTimeline.keys where !activeKeys.contains(key) {
                    appFootprintTimeline.removeValue(forKey: key)
                }
            }
        }

        return groups.map { group in
            guard let series = appFootprintTimeline[group.id], let baseline = series.first else {
                return group
            }
            // Compare against earliest sample in window (at least 15s old)
            guard now.timeIntervalSince(baseline.timestamp) >= 15 else {
                return group
            }
            let delta = Int64(group.totalMemoryBytes) - Int64(baseline.bytes)
            return group.withMemoryDelta(delta)
        }
    }

    private func recomputeIdleAppsOnly() {
        let runningApps = ProcessMonitor.snapshotRunningApps()
        self.idleApps = idleTracker.computeIdleApps(
            runningApps: runningApps,
            appGroups: self.appGroups,
            whitelist: settings.idleWhitelist,
            thresholdMinutes: settings.idleThresholdMinutes,
            now: Date()
        )
        recomputeAdvice(language: settings.language)
    }

    private func recomputeAdvice(language: AppLanguage) {
        currentAdvice = MemoryAdvisor.evaluate(
            snapshot: snapshot,
            appGroups: appGroups,
            flaggedIdleApps: flaggedIdleApps,
            language: language
        )
    }

    private func evaluateAutomationAndAlerts(snapshot: MemorySnapshot, idleApps: [IdleAppInfo]) {
        if settings.lowMemoryAlertEnabled && (snapshot.pressureLevel == .warning || snapshot.pressureLevel == .critical) {
            NotificationManager.shared.notifyLowMemoryIfNeeded(snapshot: snapshot, language: settings.language)
        }

        if settings.idleAlertEnabled {
            for app in idleApps where app.isOverThreshold && app.memoryBytes >= 150 * 1024 * 1024 {
                NotificationManager.shared.notifyIdleAppIfNeeded(
                    app: app,
                    thresholdMinutes: settings.idleThresholdMinutes,
                    language: settings.language
                )
            }
        }

        // Auto-clean when available RAM drops below threshold (5-minute cooldown)
        if settings.autoCleanEnabled && !isCleaning {
            let thresholdBytes = UInt64(settings.autoCleanThresholdGB * 1024.0 * 1024.0 * 1024.0)
            let now = Date()
            let cooldownElapsed = lastAutoCleanDate.map { now.timeIntervalSince($0) >= 300 } ?? true
            if snapshot.availableBytes < thresholdBytes && cooldownElapsed {
                lastAutoCleanDate = now
                triggerClean(mode: .smartClean)
            }
        }
    }

    public func refreshDeepPurgeAuthStatus() {
        isPasswordlessDeepPurgeEnabled = DeepPurgeAuthManager.isPasswordlessConfigured()
    }

    public func setPasswordlessDeepPurge(enabled: Bool) {
        guard !isUpdatingDeepPurgeAuth else { return }
        isUpdatingDeepPurgeAuth = true
        let language = settings.language

        Task { [weak self] in
            let outcome: DeepPurgeAuthOutcome
            if enabled {
                outcome = await DeepPurgeAuthManager.enablePasswordlessPurge(
                    andRunPurgeNow: false,
                    language: language
                )
            } else {
                outcome = await DeepPurgeAuthManager.disablePasswordlessPurge(language: language)
            }

            guard let self else { return }
            self.isUpdatingDeepPurgeAuth = false
            self.refreshDeepPurgeAuthStatus()

            let strings = L10n(self.settings.language)
            if let err = outcome.errorMessage {
                self.showToast(err)
            } else if !outcome.cancelled && outcome.success {
                self.showToast(enabled ? strings.passwordlessEnabledToast : strings.passwordlessDisabledToast)
            }
        }
    }

    public func triggerClean(
        mode: MemoryCleanMode,
        authorizePasswordlessFirst: Bool = false,
        alsoQuitIdleApps: Bool? = nil
    ) {
        guard !isCleaning else { return }
        refreshDeepPurgeAuthStatus()

        isCleaning = true
        cleaningMode = mode
        cleanStage = .preparing
        cleanProgress = 0.05

        let cleaner = self.cleaner
        let telemetry = self.telemetry
        let language = self.settings.language
        let passwordlessReady = self.isPasswordlessDeepPurgeEnabled
        let shouldQuitIdle = alsoQuitIdleApps ?? (mode == .smartClean && settings.smartCleanIncludeIdleApps)
        let idleTargets = shouldQuitIdle ? self.flaggedIdleApps : []

        let stageHandler: @Sendable (MemoryCleanStage) -> Void = { [weak self] stage in
            Task { @MainActor [weak self] in
                self?.cleanStage = stage
            }
        }
        let progressHandler: @Sendable (Double) -> Void = { [weak self] progress in
            Task { @MainActor [weak self] in
                self?.cleanProgress = progress
            }
        }

        cleanTask = Task { [weak self] in
            let baselineBefore = telemetry.readSnapshot()
            var quitCount = 0

            if !idleTargets.isEmpty {
                stageHandler(.quittingIdleApps)
                for app in idleTargets {
                    if let running = NSRunningApplication(processIdentifier: app.pid) {
                        running.terminate()
                        quitCount += 1
                    }
                }
                if quitCount > 0 {
                    try? await Task.sleep(nanoseconds: 450_000_000)
                }
            }

            let result: MemoryCleanResult
            switch mode {
            case .smartClean:
                result = await cleaner.runSmartClean(
                    preferPasswordlessPurge: passwordlessReady,
                    quitIdleCount: quitCount,
                    baselineBefore: baselineBefore,
                    onStage: stageHandler,
                    onProgress: progressHandler
                )
            case .quickRefresh:
                result = await cleaner.runQuickRefresh(
                    modeOverride: .quickRefresh,
                    baselineBefore: baselineBefore,
                    quitIdleCount: quitCount,
                    onStage: stageHandler,
                    onProgress: progressHandler
                )
            case .deepPurge:
                result = await cleaner.runDeepPurge(
                    modeOverride: .deepPurge,
                    authorizePasswordlessFirst: authorizePasswordlessFirst,
                    language: language,
                    baselineBefore: baselineBefore,
                    quitIdleCount: quitCount,
                    onStage: stageHandler,
                    onProgress: progressHandler
                )
            }

            guard let self else { return }
            self.isCleaning = false
            self.cleaningMode = nil
            self.cleanProgress = 0
            self.lastCleanResult = result
            self.refreshDeepPurgeAuthStatus()

            if !result.wasCancelled && result.errorMessage == nil {
                self.isCleanSummaryVisible = true
                self.sessionCleanCount += 1
                self.sessionTotalReclaimedBytes &+= result.reportedReclaimedBytes
                self.cleanHistory.insert(result, at: 0)
                if self.cleanHistory.count > 12 {
                    self.cleanHistory.removeLast(self.cleanHistory.count - 12)
                }
            }

            await self.performSample(includeProcesses: true)

            if let err = result.errorMessage {
                self.showToast(err)
            } else if !result.wasCancelled {
                let strings = L10n(self.settings.language)
                self.showToast(strings.reclaimedToast(bytes: result.reportedReclaimedBytes, mode: mode))
            }
        }
    }

    public func cancelClean() {
        cleanTask?.cancel()
    }

    public func executeAdvice(_ advice: MemoryAdvice) {
        guard let action = advice.action else { return }
        switch action {
        case .smartClean:
            triggerClean(mode: .smartClean)
        case .quitIdleApps:
            quitAllIdleApps()
        case .restartApp(let pid, let name, let bundlePath):
            restartApp(pid: pid, name: name, appBundlePath: bundlePath)
        case .inspectProcess:
            break
        }
    }

    public func activateApp(pid: Int32) {
        if let app = NSRunningApplication(processIdentifier: pid) {
            app.activate(options: [.activateAllWindows])
        }
    }

    public func revealInFinder(path: String?) {
        guard let path, !path.isEmpty else { return }
        let url = URL(fileURLWithPath: path)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    public func restartApp(pid: Int32, name: String, appBundlePath: String?) {
        guard pid != ProcessInfo.processInfo.processIdentifier,
              let appBundlePath,
              !appBundlePath.isEmpty else { return }

        let strings = L10n(settings.language)
        showToast(strings.restartingAppToast(name))

        let bundleURL = URL(fileURLWithPath: appBundlePath)
        if let running = NSRunningApplication(processIdentifier: pid) {
            running.terminate()
        } else {
            kill(pid, SIGTERM)
        }

        Task { [weak self] in
            // Wait up to 4 seconds for graceful exit before relaunching
            for _ in 0..<20 {
                try? await Task.sleep(nanoseconds: 200_000_000)
                if kill(pid, 0) != 0 {
                    break
                }
            }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            _ = try? await NSWorkspace.shared.openApplication(at: bundleURL, configuration: config)
            try? await Task.sleep(nanoseconds: 800_000_000)
            await self?.performSample(includeProcesses: true)
        }
    }

    public func copyProcessDiagnostics(name: String, pid: Int32, memoryBytes: UInt64, processCount: Int, path: String?) {
        let mem = ByteFormatter.format(memoryBytes, decimals: 2)
        let safePath = MemoryDiagnosticReportBuilder.redactPersonalPathTokens(in: path ?? "-")
        let text = "\(name) (PID \(pid), \(processCount) procs) — \(mem) — \(safePath)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        showToast(L10n(settings.language).processInfoCopiedToast)
    }

    public func copySystemDiagnosticReport() {
        let report = MemoryDiagnosticReportBuilder.buildMarkdownReport(
            snapshot: snapshot,
            appGroups: appGroups,
            flaggedIdleApps: flaggedIdleApps,
            lastClean: lastCleanResult,
            version: updateManager.currentVersionString,
            language: settings.language
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        showToast(L10n(settings.language).diagnosticCopiedToast)
    }

    public func quitApp(pid: Int32) {
        guard pid != ProcessInfo.processInfo.processIdentifier else { return }
        if let app = NSRunningApplication(processIdentifier: pid) {
            app.terminate()
        } else {
            kill(pid, SIGTERM)
        }
        Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            await performSample(includeProcesses: true)
        }
    }

    public func forceQuitProcess(pid: Int32) {
        guard pid != ProcessInfo.processInfo.processIdentifier else { return }
        if let app = NSRunningApplication(processIdentifier: pid) {
            app.forceTerminate()
        } else {
            kill(pid, SIGKILL)
        }
        Task {
            try? await Task.sleep(nanoseconds: 450_000_000)
            await performSample(includeProcesses: true)
        }
    }

    public func quitAllIdleApps() {
        let targets = flaggedIdleApps
        guard !targets.isEmpty else { return }
        var totalFreedEstimate: UInt64 = 0
        for app in targets {
            totalFreedEstimate &+= app.memoryBytes
            if let running = NSRunningApplication(processIdentifier: app.pid) {
                running.terminate()
            }
        }
        let zh = settings.language == .chinese
        let formatted = ByteFormatter.format(totalFreedEstimate, decimals: 1)
        showToast(zh ? "已发送退出请求给 \(targets.count) 个闲置应用（约 \(formatted)）" : "Requested quit for \(targets.count) idle apps (~\(formatted))")

        Task {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            await performSample(includeProcesses: true)
        }
    }

    public func showToast(_ message: String) {
        toastDismissTask?.cancel()
        toastMessage = message
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !Task.isCancelled {
                self?.toastMessage = nil
            }
        }
    }
}
