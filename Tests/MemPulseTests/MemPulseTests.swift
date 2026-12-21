import Foundation
import Testing
@testable import MemPulseCore

@Suite("MemPulse Core Tests")
struct MemPulseTests {
    @Test("Memory telemetry matches physical invariants")
    func memoryTelemetryInvariants() {
        let telemetry = MemoryTelemetry()
        let snapshot = telemetry.readSnapshot()

        #expect(snapshot.totalBytes > 1024 * 1024 * 1024)
        #expect(snapshot.usedBytes + snapshot.availableBytes == snapshot.totalBytes)
        #expect(snapshot.usedBytes > 0)
        #expect(snapshot.usedRatio >= 0.0 && snapshot.usedRatio <= 1.0)
        #expect(snapshot.pressurePercent >= 0 && snapshot.pressurePercent <= 100)

        let pageSize = telemetry.readPageSize()
        #expect(pageSize == 4096 || pageSize == 16384)
    }

    @Test("Process grouping rolls up helper processes into parent app")
    func processGroupingRollsUpHelpers() {
        let chromeApp = RunningAppMeta(
            pid: 100,
            name: "Google Chrome",
            bundleIdentifier: "com.google.Chrome",
            bundlePath: "/Applications/Google Chrome.app",
            isRegularApp: true,
            isActive: false
        )

        let mainProc = ProcessMemoryItem(
            pid: 100,
            ppid: 1,
            name: "Google Chrome",
            executablePath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
            memoryBytes: 300 * 1024 * 1024,
            bundleIdentifier: "com.google.Chrome",
            appBundlePath: "/Applications/Google Chrome.app",
            isUserApplication: true
        )

        let rendererHelper = ProcessMemoryItem(
            pid: 205,
            ppid: 1,
            name: "Google Chrome Helper (Renderer)",
            executablePath: "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)",
            memoryBytes: 600 * 1024 * 1024
        )

        let gpuHelper = ProcessMemoryItem(
            pid: 206,
            ppid: 100,
            name: "Google Chrome Helper (GPU)",
            executablePath: "/Applications/Google Chrome.app/Contents/Frameworks/GPU",
            memoryBytes: 250 * 1024 * 1024
        )

        let standaloneNode = ProcessMemoryItem(
            pid: 450,
            ppid: 1,
            name: "node",
            executablePath: "/usr/local/bin/node",
            memoryBytes: 180 * 1024 * 1024
        )

        let groups = ProcessMonitor.groupProcesses(
            [mainProc, rendererHelper, gpuHelper, standaloneNode],
            appsByPid: [100: chromeApp],
            regularAppsWithBundle: [chromeApp],
            allAppsWithBundle: [chromeApp],
            ppidMap: [100: 1, 205: 1, 206: 100, 450: 1],
            currentPid: 9999
        )

        #expect(groups.count == 2)
        #expect(groups[0].name == "Google Chrome")
        #expect(groups[0].processCount == 3)
        #expect(groups[0].totalMemoryBytes == (300 + 600 + 250) * 1024 * 1024)
        #expect(groups[1].name == "node")
        #expect(groups[1].totalMemoryBytes == 180 * 1024 * 1024)
    }

    @Test("Idle app tracker flags only non-whitelisted inactive apps")
    @MainActor
    func idleAppTrackerFlagsCorrectly() {
        let tracker = IdleAppTracker()
        let baseDate = Date(timeIntervalSince1970: 1_700_000_000)

        tracker.recordLaunch(bundleIdentifier: "com.example.IdleApp", at: baseDate)
        tracker.recordLaunch(bundleIdentifier: "com.example.Whitelisted", at: baseDate)
        tracker.recordActivation(bundleIdentifier: "com.example.ActiveApp", at: baseDate)

        let runningApps = [
            RunningAppMeta(pid: 10, name: "IdleApp", bundleIdentifier: "com.example.IdleApp", bundlePath: "/Applications/IdleApp.app", isRegularApp: true, isActive: false),
            RunningAppMeta(pid: 11, name: "Whitelisted", bundleIdentifier: "com.example.Whitelisted", bundlePath: "/Applications/Whitelisted.app", isRegularApp: true, isActive: false),
            RunningAppMeta(pid: 12, name: "ActiveApp", bundleIdentifier: "com.example.ActiveApp", bundlePath: "/Applications/ActiveApp.app", isRegularApp: true, isActive: true)
        ]

        let groups = [
            AppMemoryGroup(id: "g1", name: "IdleApp", bundleIdentifier: "com.example.IdleApp", appBundlePath: nil, primaryPid: 10, childProcesses: [], totalMemoryBytes: 512 * 1024 * 1024, isUserApplication: true, isCurrentProcess: false),
            AppMemoryGroup(id: "g2", name: "Whitelisted", bundleIdentifier: "com.example.Whitelisted", appBundlePath: nil, primaryPid: 11, childProcesses: [], totalMemoryBytes: 256 * 1024 * 1024, isUserApplication: true, isCurrentProcess: false),
            AppMemoryGroup(id: "g3", name: "ActiveApp", bundleIdentifier: "com.example.ActiveApp", appBundlePath: nil, primaryPid: 12, childProcesses: [], totalMemoryBytes: 1024 * 1024 * 1024, isUserApplication: true, isCurrentProcess: false)
        ]

        let fortyMinutesLater = baseDate.addingTimeInterval(40 * 60)
        let results = tracker.computeIdleApps(
            runningApps: runningApps,
            appGroups: groups,
            whitelist: ["com.example.Whitelisted"],
            thresholdMinutes: 30,
            now: fortyMinutesLater
        )

        #expect(results.count == 3)

        let idleItem = results.first { $0.bundleIdentifier == "com.example.IdleApp" }
        #expect(idleItem?.isOverThreshold == true)
        #expect(idleItem?.isWhitelisted == false)
        #expect(idleItem?.memoryBytes == 512 * 1024 * 1024)

        let whitelistedItem = results.first { $0.bundleIdentifier == "com.example.Whitelisted" }
        #expect(whitelistedItem?.isOverThreshold == false)
        #expect(whitelistedItem?.isWhitelisted == true)

        let activeItem = results.first { $0.bundleIdentifier == "com.example.ActiveApp" }
        #expect(activeItem?.isActive == true)
        #expect(activeItem?.isOverThreshold == false)
        #expect(activeItem?.idleSeconds == 0)
    }

    @Test("Byte and duration formatters produce expected output")
    func byteAndDurationFormatters() {
        #expect(ByteFormatter.format(1024 * 1024 * 1024 * 4, decimals: 2) == "4.00 GB")
        #expect(ByteFormatter.format(512 * 1024 * 1024, decimals: 1) == "512 MB")
        #expect(ByteFormatter.formatSignedDelta(Int64(384 * 1024 * 1024)) == "+384 MB")
        #expect(ByteFormatter.formatSignedDelta(-Int64(256 * 1024 * 1024)) == "-256 MB")
        #expect(ByteFormatter.formatCompactMenuBar(6_893_422_510) == "6.42 GB")
        #expect(ByteFormatter.formatDuration(45 * 60, language: .chinese) == "45 分钟")
        #expect(ByteFormatter.formatDuration(95 * 60, language: .english) == "1h 35m")
    }

    @Test("AppSettings persists new v1.1 preferences and resets cleanly")
    @MainActor
    func appSettingsPersistenceAndReset() {
        let suiteName = "com.mempulse.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults)
        settings.menuBarStyle = .dualLineStats
        settings.idleThresholdMinutes = 60
        settings.autoCleanEnabled = true
        settings.autoCleanThresholdGB = 3.5
        settings.globalHotKeysEnabled = false
        settings.smartCleanIncludeIdleApps = true

        #expect(GaugeDisplayMetric.available.next == .usedPercent)
        #expect(GaugeDisplayMetric.usedPercent.next == .pressurePercent)
        #expect(GaugeDisplayMetric.pressurePercent.next == .available)

        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.menuBarStyle == .dualLineStats)
        #expect(reloaded.idleThresholdMinutes == 60)
        #expect(reloaded.autoCleanEnabled == true)
        #expect(reloaded.autoCleanThresholdGB == 3.5)
        #expect(reloaded.globalHotKeysEnabled == false)
        #expect(reloaded.smartCleanIncludeIdleApps == true)

        reloaded.resetDefaults()
        #expect(reloaded.menuBarStyle == .miniGaugeAndAvailable)
        #expect(reloaded.idleThresholdMinutes == 30)
        #expect(reloaded.autoCleanEnabled == false)
        #expect(reloaded.globalHotKeysEnabled == true)
        #expect(reloaded.smartCleanIncludeIdleApps == false)
    }

    @Test("PanelLayoutMetrics dynamically accommodates banners in compact mode without clipping")
    func panelLayoutMetricsSizing() {
        let compactBase = PanelLayoutMetrics.popoverSize(layoutMode: .compact, showPreferences: false)
        let compactWithClean = PanelLayoutMetrics.popoverSize(
            layoutMode: .compact,
            showPreferences: false,
            hasUpdateBanner: false,
            hasCleanSummary: true
        )
        let compactWithBoth = PanelLayoutMetrics.popoverSize(
            layoutMode: .compact,
            showPreferences: false,
            hasUpdateBanner: true,
            hasCleanSummary: true
        )
        let detailed = PanelLayoutMetrics.popoverSize(layoutMode: .detailed, showPreferences: false)
        let prefsFromCompact = PanelLayoutMetrics.popoverSize(layoutMode: .compact, showPreferences: true)

        #expect(compactWithClean.height > compactBase.height)
        #expect(compactWithBoth.height > compactWithClean.height)
        #expect(detailed.width > compactBase.width)
        #expect(detailed.height > compactWithBoth.height)
        #expect(prefsFromCompact.width == PanelLayoutMetrics.preferencesWidth)
        #expect(prefsFromCompact.height == PanelLayoutMetrics.preferencesHeight)
    }

    @Test("MemoryCleanResult computes cache flush, free gain, and pressure drop")
    func memoryCleanResultMetrics() {
        let mb: UInt64 = 1024 * 1024
        let result = MemoryCleanResult(
            mode: .smartClean,
            beforeAvailableBytes: 4_000 * mb,
            afterAvailableBytes: 4_400 * mb,
            beforeFreeBytes: 600 * mb,
            afterFreeBytes: 2_300 * mb,
            beforeCachedBytes: 3_400 * mb,
            afterCachedBytes: 1_500 * mb,
            beforeCompressedBytes: 1_200 * mb,
            afterCompressedBytes: 1_200 * mb,
            beforePressurePercent: 44,
            afterPressurePercent: 28,
            quitIdleAppCount: 2,
            stopReason: .cachePlateauReached,
            durationSeconds: 0.72
        )

        #expect(result.reclaimedAvailableBytes == 400 * mb)
        #expect(result.reclaimedFreeBytes == 1_700 * mb)
        #expect(result.flushedCacheBytes == 1_900 * mb)
        #expect(result.reportedReclaimedBytes == 1_900 * mb)
        #expect(result.pressureDrop == 16)
        #expect(result.stopReason == .cachePlateauReached)
    }

    @Test("MemoryAdvisor detects rapid app growth and distinguishes high app RAM from high cache")
    func memoryAdvisorEvaluation() {
        let gb: UInt64 = 1024 * 1024 * 1024
        let mb: UInt64 = 1024 * 1024

        let normalSnap = MemorySnapshot(
            timestamp: Date(),
            totalBytes: 16 * gb,
            appBytes: 6 * gb,
            wiredBytes: 3 * gb,
            compressedBytes: 1 * gb,
            cachedFilesBytes: 2 * gb,
            freeBytes: 4 * gb,
            activeBytes: 5 * gb,
            inactiveBytes: 2 * gb,
            purgeableBytes: 200 * mb,
            storedInCompressorBytes: 2_400 * mb,
            swap: .empty,
            pressureLevel: .normal,
            memoryStatusFreePercent: 72
        )

        let growingBrowser = AppMemoryGroup(
            id: "com.example.Browser",
            name: "Example Browser",
            bundleIdentifier: "com.example.Browser",
            appBundlePath: "/Applications/ExampleBrowser.app",
            primaryPid: 888,
            childProcesses: [],
            totalMemoryBytes: 2_200 * mb,
            memoryDeltaBytes: Int64(420 * mb),
            isUserApplication: true,
            isCurrentProcess: false
        )

        #expect(growingBrowser.isRapidlyGrowing == true)
        let growthAdvice = MemoryAdvisor.evaluate(
            snapshot: normalSnap,
            appGroups: [growingBrowser],
            flaggedIdleApps: [],
            language: .chinese
        )
        #expect(growthAdvice?.severity == .warning)
        #expect(growthAdvice?.id.hasPrefix("growth-") == true)

        // Warning pressure with minimal cache should honestly advise closing/restarting top app
        let tightAppSnap = MemorySnapshot(
            timestamp: Date(),
            totalBytes: 16 * gb,
            appBytes: 11 * gb,
            wiredBytes: 3 * gb,
            compressedBytes: 1_500 * mb,
            cachedFilesBytes: 300 * mb,
            freeBytes: 200 * mb,
            activeBytes: 10 * gb,
            inactiveBytes: 1 * gb,
            purgeableBytes: 20 * mb,
            storedInCompressorBytes: 3 * gb,
            swap: SwapUsageInfo(totalBytes: 4 * gb, usedBytes: 1 * gb, freeBytes: 3 * gb, isEncrypted: true),
            pressureLevel: .warning,
            memoryStatusFreePercent: 18
        )
        let honestAdvice = MemoryAdvisor.evaluate(
            snapshot: tightAppSnap,
            appGroups: [growingBrowser.withMemoryDelta(0)],
            flaggedIdleApps: [],
            language: .english
        )
        #expect(honestAdvice?.id.hasPrefix("pressure-app-") == true)
    }

    @Test("Diagnostic report builder outputs Markdown and redacts home directory paths")
    func diagnosticReportRedaction() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let samplePath = "\(home)/Projects/SecretDaemon"
        let redacted = MemoryDiagnosticReportBuilder.redactPersonalPathTokens(in: samplePath)
        #expect(!redacted.contains(home))
        #expect(redacted.hasPrefix("~/"))

        let report = MemoryDiagnosticReportBuilder.buildMarkdownReport(
            snapshot: .placeholder,
            appGroups: [],
            flaggedIdleApps: [],
            lastClean: nil,
            version: "1.1.0",
            language: .english
        )
        #expect(report.contains("MemPulse v1.1.0"))
        #expect(report.contains("Physical RAM"))
    }

    @Test("Critical system processes are protected from accidental termination")
    func protectedSystemProcessesCannotBeKilled() {
        let loginwindow = ProcessMemoryItem(
            pid: 178,
            ppid: 1,
            name: "loginwindow",
            executablePath: "/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow",
            memoryBytes: 1_000_000_000,
            bundleIdentifier: "com.apple.loginwindow"
        )
        let chrome = ProcessMemoryItem(
            pid: 500,
            ppid: 1,
            name: "Google Chrome",
            executablePath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
            memoryBytes: 500_000_000,
            bundleIdentifier: "com.google.Chrome"
        )
        #expect(loginwindow.isProtectedSystemProcess == true)
        #expect(chrome.isProtectedSystemProcess == false)
    }

    @Test("Deep purge sudoers rule strictly validates username and limits to /usr/sbin/purge")
    func deepPurgeSudoersRuleValidation() {
        #expect(DeepPurgeAuthManager.isSafeUsername("alice") == true)
        #expect(DeepPurgeAuthManager.isSafeUsername("user.name_1-a") == true)
        #expect(DeepPurgeAuthManager.isSafeUsername("") == false)
        #expect(DeepPurgeAuthManager.isSafeUsername("root ALL=(ALL) NOPASSWD: ALL") == false)
        #expect(DeepPurgeAuthManager.isSafeUsername("alice;rm") == false)
        #expect(DeepPurgeAuthManager.isSafeUsername("user\nnewline") == false)

        let rule = DeepPurgeAuthManager.buildSudoersRule(username: "alice")
        #expect(rule == "alice ALL=(root) NOPASSWD: /usr/sbin/purge \"\"\n")
        #expect(DeepPurgeAuthManager.buildSudoersRule(username: "bad user") == nil)
    }

    @Test("Semantic version parsing and comparison handles release and prerelease tags")
    func semanticVersionComparison() {
        let v100 = AppSemanticVersion(parsing: "v1.0.0")!
        let v101 = AppSemanticVersion(parsing: "1.0.1")!
        let v110 = AppSemanticVersion(parsing: "v1.1.0")!
        let v200Beta = AppSemanticVersion(parsing: "v2.0.0-beta.1")!
        let v200 = AppSemanticVersion(parsing: "2.0.0")!

        #expect(v100 < v101)
        #expect(v101 < v110)
        #expect(v110 < v200Beta)
        #expect(v200Beta < v200)
        #expect(AppSemanticVersion(parsing: "invalid") == nil)
    }

    @Test("GitHub release JSON parser selects zip asset and parses SHA256SUMS")
    func githubReleaseParserAndChecksums() {
        let json = """
        {
          "tag_name": "v1.2.0",
          "name": "MemPulse v1.2.0",
          "body": "Added built-in one-click updater.",
          "html_url": "https://github.com/example/MemPulse/releases/tag/v1.2.0",
          "published_at": "2026-12-09T00:00:00Z",
          "draft": false,
          "prerelease": false,
          "assets": [
            {
              "name": "MemPulse-1.2.0-arm64.dmg",
              "browser_download_url": "https://github.com/example/MemPulse/releases/download/v1.2.0/MemPulse-1.2.0-arm64.dmg",
              "size": 2200000
            },
            {
              "name": "MemPulse-1.2.0-arm64.zip",
              "browser_download_url": "https://github.com/example/MemPulse/releases/download/v1.2.0/MemPulse-1.2.0-arm64.zip",
              "size": 1950000
            },
            {
              "name": "SHA256SUMS.txt",
              "browser_download_url": "https://github.com/example/MemPulse/releases/download/v1.2.0/SHA256SUMS.txt",
              "size": 180
            }
          ]
        }
        """.data(using: .utf8)!

        let release = GitHubReleaseParser.parseReleaseJSON(json)
        #expect(release != nil)
        #expect(release?.version == AppSemanticVersion(major: 1, minor: 2, patch: 0))
        #expect(release?.downloadAssetName == "MemPulse-1.2.0-arm64.zip")
        #expect(release?.supportsInAppInstall == true)
        #expect(release?.checksumsURL != nil)

        let sums = """
        aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  MemPulse-1.2.0-arm64.dmg
        0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef  MemPulse-1.2.0-arm64.zip
        """
        let parsed = GitHubReleaseParser.parseSHA256Checksum(from: sums, matchingFilename: "MemPulse-1.2.0-arm64.zip")
        #expect(parsed == "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef")
    }

    @Test("Live process monitor samples running user processes")
    func liveProcessMonitorSamplesProcesses() {
        let monitor = ProcessMonitor()
        let result = monitor.sampleProcesses(runningApps: [])
        #expect(!result.processes.isEmpty)
    }
}
