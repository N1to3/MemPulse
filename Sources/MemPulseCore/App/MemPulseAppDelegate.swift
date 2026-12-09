import AppKit
import SwiftUI
import Combine

@MainActor
public final class MemPulseAppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private let store = MemoryStore()
    private let popoverUIState = PopoverUIState()
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var standaloneWindow: NSWindow?
    private var eventMonitor: Any?
    private var cancellables: Set<AnyCancellable> = []

    public override init() {
        super.init()
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        applyActivationPolicy()
        setupStatusItem()
        setupPopover()
        bindSettings()

        store.onSnapshotUpdated = { [weak self] snapshot in
            self?.updateStatusBar(snapshot: snapshot)
        }
        store.startMonitoring()

        if CommandLine.arguments.contains("--window") {
            openStandaloneWindow()
        } else {
            // Brief delay so the status item has settled in the menu bar, then greet with popover
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                self?.showPopover()
            }
        }
    }

    public func applicationWillTerminate(_ notification: Notification) {
        store.stopMonitoring()
        removeEventMonitor()
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let window = standaloneWindow, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        } else {
            showPopover()
        }
        return true
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(handleStatusItemClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        updateStatusBar(snapshot: store.snapshot)
    }

    private func setupPopover() {
        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        let rootView = PopoverContainerView(
            store: store,
            uiState: popoverUIState,
            onPopOutWindow: { [weak self] in
                self?.closePopover()
                self?.openStandaloneWindow()
            },
            onQuitApp: {
                NSApp.terminate(nil)
            }
        )
        let hosting = NSHostingController(rootView: rootView)
        popover.contentViewController = hosting
        updatePopoverSize()
        applyAppearance()
    }

    private func bindSettings() {
        store.settings.$menuBarStyle
            .sink { [weak self] _ in
                guard let self else { return }
                self.updateStatusBar(snapshot: self.store.snapshot)
            }
            .store(in: &cancellables)

        store.$isCleaning
            .sink { [weak self] _ in
                guard let self else { return }
                self.updateStatusBar(snapshot: self.store.snapshot)
            }
            .store(in: &cancellables)

        store.settings.$layoutMode
            .sink { [weak self] _ in
                self?.updatePopoverSize()
            }
            .store(in: &cancellables)

        popoverUIState.$showPreferences
            .sink { [weak self] _ in
                self?.updatePopoverSize()
            }
            .store(in: &cancellables)

        store.settings.$theme
            .sink { [weak self] _ in
                self?.applyAppearance()
            }
            .store(in: &cancellables)

        store.settings.$showInDock
            .sink { [weak self] _ in
                self?.applyActivationPolicy()
            }
            .store(in: &cancellables)

        store.settings.$floatingWindowPinned
            .sink { [weak self] pinned in
                self?.standaloneWindow?.level = pinned ? .floating : .normal
            }
            .store(in: &cancellables)
    }

    private func applyActivationPolicy() {
        let shouldShowDock = store.settings.showInDock || (standaloneWindow?.isVisible == true)
        let target: NSApplication.ActivationPolicy = shouldShowDock ? .regular : .accessory
        if NSApp.activationPolicy() != target {
            NSApp.setActivationPolicy(target)
        }
    }

    private func applyAppearance() {
        let appearance = store.settings.theme.nsAppearance
        popover?.appearance = appearance
        standaloneWindow?.appearance = appearance
    }

    private func updatePopoverSize() {
        guard let popover else { return }
        if popoverUIState.showPreferences {
            popover.contentSize = NSSize(width: 396, height: 654)
        } else {
            switch store.settings.layoutMode {
            case .detailed:
                popover.contentSize = NSSize(width: 396, height: 694)
            case .compact:
                popover.contentSize = NSSize(width: 316, height: 302)
            }
        }
    }

    private func updateStatusBar(snapshot: MemorySnapshot) {
        guard let button = statusItem?.button else { return }
        StatusBarIconRenderer.apply(
            to: button,
            snapshot: snapshot,
            style: store.settings.menuBarStyle,
            isCleaning: store.isCleaning
        )
    }

    @objc private func handleStatusItemClick(_ sender: AnyObject?) {
        guard let event = NSApp.currentEvent else {
            togglePopover()
            return
        }

        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            closePopover()
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    private func togglePopover() {
        if popover.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    private func syncUIVisibility() {
        store.isUIVisible = (popover?.isShown == true) || (standaloneWindow?.isVisible == true)
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        updatePopoverSize()
        applyAppearance()
        store.refreshDeepPurgeAuthStatus()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        installEventMonitor()
        syncUIVisibility()
    }

    private func closePopover() {
        popover.performClose(nil)
        removeEventMonitor()
        syncUIVisibility()
    }

    public func popoverDidClose(_ notification: Notification) {
        removeEventMonitor()
        syncUIVisibility()
    }

    private func installEventMonitor() {
        removeEventMonitor()
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.store.isCleaning || self.store.isUpdatingDeepPurgeAuth {
                    return
                }
                if self.popover.isShown {
                    self.closePopover()
                }
            }
        }
    }

    private func removeEventMonitor() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }

    private func showContextMenu() {
        let strings = L10n(store.settings.language)
        let menu = NSMenu()

        let avail = ByteFormatter.format(store.snapshot.availableBytes, decimals: 2)
        let summaryTitle = "\(strings.availableLabel): \(avail) · \(strings.pressureLabel) \(store.snapshot.pressurePercent)%"
        let summaryItem = NSMenuItem(title: summaryTitle, action: nil, keyEquivalent: "")
        summaryItem.isEnabled = false
        menu.addItem(summaryItem)
        menu.addItem(.separator())

        let openItem = NSMenuItem(title: strings.openDashboard, action: #selector(menuOpenPopover), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        let quickItem = NSMenuItem(title: strings.quickRefresh, action: #selector(menuQuickRefresh), keyEquivalent: "r")
        quickItem.target = self
        menu.addItem(quickItem)

        let deepItem = NSMenuItem(title: strings.deepPurge, action: #selector(menuDeepPurge), keyEquivalent: "")
        deepItem.target = self
        menu.addItem(deepItem)

        menu.addItem(.separator())

        let modeTitle = store.settings.layoutMode == .detailed ? strings.switchToCompact : strings.switchToDetailed
        let modeItem = NSMenuItem(title: modeTitle, action: #selector(menuToggleLayout), keyEquivalent: "")
        modeItem.target = self
        menu.addItem(modeItem)

        let windowItem = NSMenuItem(title: strings.popOutWindow, action: #selector(menuOpenWindow), keyEquivalent: "w")
        windowItem.target = self
        menu.addItem(windowItem)

        let prefsItem = NSMenuItem(title: strings.preferences, action: #selector(menuOpenPreferences), keyEquivalent: ",")
        prefsItem.target = self
        menu.addItem(prefsItem)

        let updateItem = NSMenuItem(title: strings.checkForUpdates, action: #selector(menuCheckForUpdates), keyEquivalent: "u")
        updateItem.target = self
        menu.addItem(updateItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: strings.quitApp, action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func menuOpenPopover() { showPopover() }
    @objc private func menuQuickRefresh() { store.triggerClean(mode: .quickRefresh) }
    @objc private func menuDeepPurge() {
        if store.isPasswordlessDeepPurgeEnabled {
            store.triggerClean(mode: .deepPurge)
        } else {
            store.triggerClean(mode: .deepPurge, authorizePasswordlessFirst: true)
        }
    }
    @objc private func menuToggleLayout() {
        store.settings.layoutMode = store.settings.layoutMode == .detailed ? .compact : .detailed
    }
    @objc private func menuOpenWindow() { openStandaloneWindow() }
    @objc private func menuOpenPreferences() {
        popoverUIState.showPreferences = true
        showPopover()
    }
    @objc private func menuCheckForUpdates() {
        popoverUIState.showPreferences = true
        showPopover()
        Task {
            await store.updateManager.checkForUpdates(silent: false, language: store.settings.language)
        }
    }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    public func openStandaloneWindow() {
        if let existing = standaloneWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            applyActivationPolicy()
            return
        }

        let contentRect = NSRect(x: 0, y: 0, width: 412, height: 676)
        let window = NSWindow(
            contentRect: contentRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "MemPulse"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.minSize = NSSize(width: 320, height: 320)
        window.maxSize = NSSize(width: 560, height: 900)
        window.delegate = self
        window.level = store.settings.floatingWindowPinned ? .floating : .normal
        window.appearance = store.settings.theme.nsAppearance

        let rootView = StandaloneWindowContainerView(
            store: store,
            onQuitApp: { NSApp.terminate(nil) }
        )
        window.contentViewController = NSHostingController(rootView: rootView)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        self.standaloneWindow = window
        applyActivationPolicy()
        syncUIVisibility()
    }

    public func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSWindow) == standaloneWindow {
            standaloneWindow = nil
            applyActivationPolicy()
            syncUIVisibility()
        }
    }
}

private struct VisualEffectBlurView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

@MainActor
private final class PopoverUIState: ObservableObject {
    @Published var showPreferences: Bool = false
}

private struct PopoverContainerView: View {
    @ObservedObject var store: MemoryStore
    @ObservedObject var uiState: PopoverUIState
    let onPopOutWindow: () -> Void
    let onQuitApp: () -> Void

    var body: some View {
        ZStack {
            VisualEffectBlurView(material: .popover, blendingMode: .behindWindow)
                .ignoresSafeArea()
            DashboardView(
                store: store,
                isStandaloneWindow: false,
                showPreferences: $uiState.showPreferences,
                onPopOutWindow: onPopOutWindow,
                onQuitApp: onQuitApp
            )
        }
        .frame(
            width: (uiState.showPreferences || store.settings.layoutMode == .detailed) ? 396 : 316,
            height: uiState.showPreferences ? 654 : (store.settings.layoutMode == .detailed ? 694 : 302)
        )
    }
}

private struct StandaloneWindowContainerView: View {
    @ObservedObject var store: MemoryStore
    @ViewState private var showPreferences = false
    let onQuitApp: () -> Void

    var body: some View {
        ZStack {
            VisualEffectBlurView(material: .hudWindow, blendingMode: .behindWindow)
                .ignoresSafeArea()
            DashboardView(
                store: store,
                isStandaloneWindow: true,
                showPreferences: $showPreferences,
                onPopOutWindow: {},
                onQuitApp: onQuitApp
            )
            .padding(.top, 22) // Clear native traffic light buttons cleanly
        }
        .frame(minWidth: 320, minHeight: 320)
    }
}
