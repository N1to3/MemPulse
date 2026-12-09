import Foundation
import AppKit

@MainActor
public final class IdleAppTracker {
    private var lastActiveDates: [String: Date] = [:]
    private var currentFrontmostBundleID: String?
    private var observers: [NSObjectProtocol] = []

    public init() {
        seedRunningApps()
        setupObservers()
    }

    deinit {
        let nc = NSWorkspace.shared.notificationCenter
        for obs in observers {
            nc.removeObserver(obs)
        }
    }

    private func seedRunningApps() {
        let now = Date()
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            guard let bundleID = app.bundleIdentifier else { continue }
            lastActiveDates[bundleID] = now
            if app.isActive {
                currentFrontmostBundleID = bundleID
            }
        }
    }

    private func setupObservers() {
        let nc = NSWorkspace.shared.notificationCenter

        let activateObs = nc.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let bundleID = app.bundleIdentifier else { return }
            Task { @MainActor [weak self] in
                self?.recordActivation(bundleIdentifier: bundleID, at: Date())
            }
        }

        let launchObs = nc.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.activationPolicy == .regular,
                  let bundleID = app.bundleIdentifier else { return }
            Task { @MainActor [weak self] in
                self?.recordLaunch(bundleIdentifier: bundleID, at: Date())
            }
        }

        let termObs = nc.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let bundleID = app.bundleIdentifier else { return }
            Task { @MainActor [weak self] in
                self?.recordTermination(bundleIdentifier: bundleID)
            }
        }

        observers = [activateObs, launchObs, termObs]
    }

    public func recordActivation(bundleIdentifier: String, at date: Date) {
        if let prev = currentFrontmostBundleID, prev != bundleIdentifier {
            lastActiveDates[prev] = date
        }
        currentFrontmostBundleID = bundleIdentifier
        lastActiveDates[bundleIdentifier] = date
    }

    public func recordLaunch(bundleIdentifier: String, at date: Date) {
        lastActiveDates[bundleIdentifier] = date
    }

    public func recordTermination(bundleIdentifier: String) {
        lastActiveDates.removeValue(forKey: bundleIdentifier)
        if currentFrontmostBundleID == bundleIdentifier {
            currentFrontmostBundleID = nil
        }
    }

    public func computeIdleApps(
        runningApps: [RunningAppMeta],
        appGroups: [AppMemoryGroup],
        whitelist: Set<String>,
        thresholdMinutes: Int,
        now: Date = Date()
    ) -> [IdleAppInfo] {
        let currentPid = ProcessInfo.processInfo.processIdentifier
        let thresholdSeconds = TimeInterval(max(1, thresholdMinutes) * 60)

        var memoryByBundleID: [String: UInt64] = [:]
        var memoryByPid: [Int32: UInt64] = [:]
        for group in appGroups {
            if let bid = group.bundleIdentifier {
                memoryByBundleID[bid, default: 0] &+= group.totalMemoryBytes
            }
            memoryByPid[group.primaryPid] = group.totalMemoryBytes
        }

        var results: [IdleAppInfo] = []
        var seenBundles: Set<String> = []

        for app in runningApps where app.isRegularApp {
            guard app.pid != currentPid,
                  let bundleID = app.bundleIdentifier,
                  !seenBundles.contains(bundleID) else { continue }
            seenBundles.insert(bundleID)

            if app.isActive {
                lastActiveDates[bundleID] = now
                currentFrontmostBundleID = bundleID
            } else if lastActiveDates[bundleID] == nil {
                lastActiveDates[bundleID] = now
            }

            let isActive = app.isActive || bundleID == currentFrontmostBundleID
            let lastSeen = lastActiveDates[bundleID] ?? now
            let idleSeconds = isActive ? 0 : max(0, now.timeIntervalSince(lastSeen))
            let isWhitelisted = whitelist.contains(bundleID)
            let isOverThreshold = !isActive && !isWhitelisted && idleSeconds >= thresholdSeconds
            let memBytes = memoryByBundleID[bundleID] ?? memoryByPid[app.pid] ?? 0

            results.append(
                IdleAppInfo(
                    id: bundleID,
                    pid: app.pid,
                    name: app.name,
                    bundleIdentifier: bundleID,
                    appBundlePath: app.bundlePath,
                    memoryBytes: memBytes,
                    idleSeconds: idleSeconds,
                    isActive: isActive,
                    isWhitelisted: isWhitelisted,
                    isOverThreshold: isOverThreshold
                )
            )
        }

        // Sort: flagged idle apps first (by memory desc), then idle duration desc, then active apps last
        return results.sorted { lhs, rhs in
            if lhs.isOverThreshold != rhs.isOverThreshold {
                return lhs.isOverThreshold && !rhs.isOverThreshold
            }
            if lhs.isActive != rhs.isActive {
                return !lhs.isActive && rhs.isActive
            }
            if abs(lhs.idleSeconds - rhs.idleSeconds) > 30 {
                return lhs.idleSeconds > rhs.idleSeconds
            }
            return lhs.memoryBytes > rhs.memoryBytes
        }
    }
}
