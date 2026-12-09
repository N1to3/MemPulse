import Foundation
import AppKit

public enum MenuBarStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case iconAndAvailable
    case miniGaugeAndAvailable
    case iconAndUsedPercent
    case usedSlashTotal
    case iconOnly

    public var id: String { rawValue }
}

public enum LayoutMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case detailed
    case compact

    public var id: String { rawValue }
}

public enum AppTheme: String, CaseIterable, Codable, Sendable, Identifiable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

public enum AppLanguage: String, CaseIterable, Codable, Sendable, Identifiable {
    case chinese = "zh-Hans"
    case english = "en"

    public var id: String { rawValue }

    public static var systemDefault: AppLanguage {
        let preferred = Locale.preferredLanguages.first ?? "zh-Hans"
        return preferred.lowercased().hasPrefix("zh") ? .chinese : .english
    }
}

public enum GaugeDisplayMetric: String, CaseIterable, Codable, Sendable {
    case available
    case usedPercent
}

@MainActor
public final class AppSettings: ObservableObject {
    public static let defaultWhitelistedBundleIDs: Set<String> = [
        "com.apple.finder",
        "com.apple.Music",
        "com.apple.Terminal",
        "com.googlecode.iterm2",
        "com.tencent.xinWeChat",
        "com.mempulse.app"
    ]

    private let defaults: UserDefaults

    @Published public var menuBarStyle: MenuBarStyle {
        didSet { defaults.set(menuBarStyle.rawValue, forKey: Keys.menuBarStyle) }
    }

    @Published public var layoutMode: LayoutMode {
        didSet { defaults.set(layoutMode.rawValue, forKey: Keys.layoutMode) }
    }

    @Published public var theme: AppTheme {
        didSet { defaults.set(theme.rawValue, forKey: Keys.theme) }
    }

    @Published public var language: AppLanguage {
        didSet { defaults.set(language.rawValue, forKey: Keys.language) }
    }

    @Published public var gaugeMetric: GaugeDisplayMetric {
        didSet { defaults.set(gaugeMetric.rawValue, forKey: Keys.gaugeMetric) }
    }

    @Published public var refreshInterval: Double {
        didSet { defaults.set(refreshInterval, forKey: Keys.refreshInterval) }
    }

    @Published public var autoCleanEnabled: Bool {
        didSet { defaults.set(autoCleanEnabled, forKey: Keys.autoCleanEnabled) }
    }

    /// Available memory threshold in GB below which auto-refresh runs
    @Published public var autoCleanThresholdGB: Double {
        didSet { defaults.set(autoCleanThresholdGB, forKey: Keys.autoCleanThresholdGB) }
    }

    @Published public var lowMemoryAlertEnabled: Bool {
        didSet { defaults.set(lowMemoryAlertEnabled, forKey: Keys.lowMemoryAlertEnabled) }
    }

    @Published public var idleAlertEnabled: Bool {
        didSet { defaults.set(idleAlertEnabled, forKey: Keys.idleAlertEnabled) }
    }

    /// Minutes of inactivity before an app is flagged as idle
    @Published public var idleThresholdMinutes: Int {
        didSet { defaults.set(idleThresholdMinutes, forKey: Keys.idleThresholdMinutes) }
    }

    @Published public var idleWhitelist: Set<String> {
        didSet { defaults.set(Array(idleWhitelist).sorted(), forKey: Keys.idleWhitelist) }
    }

    @Published public var showInDock: Bool {
        didSet { defaults.set(showInDock, forKey: Keys.showInDock) }
    }

    @Published public var floatingWindowPinned: Bool {
        didSet { defaults.set(floatingWindowPinned, forKey: Keys.floatingWindowPinned) }
    }

    @Published public var launchAtLogin: Bool {
        didSet {
            defaults.set(launchAtLogin, forKey: Keys.launchAtLogin)
            LaunchAgentManager.setEnabled(launchAtLogin)
        }
    }

    @Published public var autoCheckUpdates: Bool {
        didSet { defaults.set(autoCheckUpdates, forKey: Keys.autoCheckUpdates) }
    }

    private enum Keys {
        static let menuBarStyle = "mempulse.menuBarStyle"
        static let layoutMode = "mempulse.layoutMode"
        static let theme = "mempulse.theme"
        static let language = "mempulse.language"
        static let gaugeMetric = "mempulse.gaugeMetric"
        static let refreshInterval = "mempulse.refreshInterval"
        static let autoCleanEnabled = "mempulse.autoCleanEnabled"
        static let autoCleanThresholdGB = "mempulse.autoCleanThresholdGB"
        static let lowMemoryAlertEnabled = "mempulse.lowMemoryAlertEnabled"
        static let idleAlertEnabled = "mempulse.idleAlertEnabled"
        static let idleThresholdMinutes = "mempulse.idleThresholdMinutes"
        static let idleWhitelist = "mempulse.idleWhitelist"
        static let showInDock = "mempulse.showInDock"
        static let floatingWindowPinned = "mempulse.floatingWindowPinned"
        static let launchAtLogin = "mempulse.launchAtLogin"
        static let autoCheckUpdates = "mempulse.autoCheckUpdates"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        self.menuBarStyle = MenuBarStyle(rawValue: defaults.string(forKey: Keys.menuBarStyle) ?? "") ?? .miniGaugeAndAvailable
        self.layoutMode = LayoutMode(rawValue: defaults.string(forKey: Keys.layoutMode) ?? "") ?? .detailed
        self.theme = AppTheme(rawValue: defaults.string(forKey: Keys.theme) ?? "") ?? .system
        self.language = AppLanguage(rawValue: defaults.string(forKey: Keys.language) ?? "") ?? .systemDefault
        self.gaugeMetric = GaugeDisplayMetric(rawValue: defaults.string(forKey: Keys.gaugeMetric) ?? "") ?? .available

        let savedInterval = defaults.double(forKey: Keys.refreshInterval)
        self.refreshInterval = savedInterval > 0 ? savedInterval : 2.0

        self.autoCleanEnabled = defaults.object(forKey: Keys.autoCleanEnabled) as? Bool ?? false
        let savedThreshold = defaults.double(forKey: Keys.autoCleanThresholdGB)
        self.autoCleanThresholdGB = savedThreshold > 0 ? savedThreshold : 2.0

        self.lowMemoryAlertEnabled = defaults.object(forKey: Keys.lowMemoryAlertEnabled) as? Bool ?? true
        self.idleAlertEnabled = defaults.object(forKey: Keys.idleAlertEnabled) as? Bool ?? true

        let savedIdleMinutes = defaults.integer(forKey: Keys.idleThresholdMinutes)
        self.idleThresholdMinutes = savedIdleMinutes > 0 ? savedIdleMinutes : 30

        if let savedList = defaults.stringArray(forKey: Keys.idleWhitelist) {
            self.idleWhitelist = Set(savedList)
        } else {
            self.idleWhitelist = Self.defaultWhitelistedBundleIDs
        }

        self.showInDock = defaults.object(forKey: Keys.showInDock) as? Bool ?? false
        self.floatingWindowPinned = defaults.object(forKey: Keys.floatingWindowPinned) as? Bool ?? false
        self.launchAtLogin = defaults.object(forKey: Keys.launchAtLogin) as? Bool ?? LaunchAgentManager.isEnabled()
        self.autoCheckUpdates = defaults.object(forKey: Keys.autoCheckUpdates) as? Bool ?? true
    }

    public func toggleWhitelist(bundleIdentifier: String) {
        if idleWhitelist.contains(bundleIdentifier) {
            idleWhitelist.remove(bundleIdentifier)
        } else {
            idleWhitelist.insert(bundleIdentifier)
        }
    }

    public func resetDefaults() {
        menuBarStyle = .miniGaugeAndAvailable
        layoutMode = .detailed
        theme = .system
        gaugeMetric = .available
        refreshInterval = 2.0
        autoCleanEnabled = false
        autoCleanThresholdGB = 2.0
        lowMemoryAlertEnabled = true
        idleAlertEnabled = true
        idleThresholdMinutes = 30
        idleWhitelist = Self.defaultWhitelistedBundleIDs
        showInDock = false
        floatingWindowPinned = false
        autoCheckUpdates = true
    }
}

public enum LaunchAgentManager {
    public static let label = "com.mempulse.app"

    public static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    public static func isEnabled() -> Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    public static func setEnabled(_ enabled: Bool) {
        let fm = FileManager.default
        if !enabled {
            try? fm.removeItem(at: plistURL)
            return
        }

        guard let executablePath = Bundle.main.executablePath,
              !executablePath.contains("/.build/") else {
            // Avoid registering transient swift test/dev binaries as launch agents
            return
        }

        let dir = plistURL.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [executablePath],
            "RunAtLoad": true,
            "KeepAlive": false,
            "ProcessType": "Interactive"
        ]

        if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
            try? data.write(to: plistURL, options: .atomic)
        }
    }
}
