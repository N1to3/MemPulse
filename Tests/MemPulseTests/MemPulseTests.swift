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
        #expect(ByteFormatter.formatCompactMenuBar(6_893_422_510) == "6.42 GB")
        #expect(ByteFormatter.formatDuration(45 * 60, language: .chinese) == "45 分钟")
        #expect(ByteFormatter.formatDuration(95 * 60, language: .english) == "1h 35m")
    }

    @Test("AppSettings persists and resets cleanly")
    @MainActor
    func appSettingsPersistenceAndReset() {
        let suiteName = "com.mempulse.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults)
        settings.menuBarStyle = .iconAndUsedPercent
        settings.idleThresholdMinutes = 60
        settings.autoCleanEnabled = true
        settings.autoCleanThresholdGB = 3.5

        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.menuBarStyle == .iconAndUsedPercent)
        #expect(reloaded.idleThresholdMinutes == 60)
        #expect(reloaded.autoCleanEnabled == true)
        #expect(reloaded.autoCleanThresholdGB == 3.5)

        reloaded.resetDefaults()
        #expect(reloaded.menuBarStyle == .miniGaugeAndAvailable)
        #expect(reloaded.idleThresholdMinutes == 30)
        #expect(reloaded.autoCleanEnabled == false)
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
