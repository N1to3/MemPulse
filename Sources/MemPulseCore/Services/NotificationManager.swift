import Foundation
import UserNotifications

@MainActor
public final class NotificationManager {
    public static let shared = NotificationManager()

    private var hasRequestedAuth = false
    private var lastLowMemoryAlert: Date?
    private var lastIdleAlertByBundle: [String: Date] = [:]

    private init() {}

    private var isBundledApp: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    public func requestAuthorizationIfNeeded() {
        guard isBundledApp, !hasRequestedAuth else { return }
        hasRequestedAuth = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    public func notifyLowMemoryIfNeeded(snapshot: MemorySnapshot, language: AppLanguage) {
        guard isBundledApp else { return }
        let now = Date()
        if let last = lastLowMemoryAlert, now.timeIntervalSince(last) < 600 {
            return
        }
        lastLowMemoryAlert = now
        requestAuthorizationIfNeeded()

        let strings = L10n(language)
        let content = UNMutableNotificationContent()
        content.title = strings.lowMemoryNotifTitle
        content.body = strings.lowMemoryNotifBody(
            available: ByteFormatter.format(snapshot.availableBytes, decimals: 2),
            pressure: snapshot.pressurePercent
        )
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "mempulse.low-memory.\(Int(now.timeIntervalSince1970))",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    public func notifyIdleAppIfNeeded(app: IdleAppInfo, thresholdMinutes: Int, language: AppLanguage) {
        guard isBundledApp else { return }
        let now = Date()
        if let last = lastIdleAlertByBundle[app.bundleIdentifier], now.timeIntervalSince(last) < 1800 {
            return
        }
        lastIdleAlertByBundle[app.bundleIdentifier] = now
        requestAuthorizationIfNeeded()

        let strings = L10n(language)
        let content = UNMutableNotificationContent()
        content.title = strings.idleNotifTitle
        content.body = strings.idleNotifBody(
            name: app.name,
            minutes: thresholdMinutes,
            memory: ByteFormatter.format(app.memoryBytes, decimals: 1)
        )
        content.sound = nil

        let request = UNNotificationRequest(
            identifier: "mempulse.idle.\(app.bundleIdentifier)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
