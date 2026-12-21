import AppKit
import SwiftUI
import Combine

@MainActor
public final class MemPulseAppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private let store = MemoryStore()
    private let popoverUIState = PanelUIState()
    private let standaloneUIState = PanelUIState()

    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var standaloneWindow: NSWindow?
    private var globalMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var lastPopoverCloseTime: CFAbsoluteTime = 0
    private var cancellables: Set<AnyCancellable> = []

    public override init() {
        super.init()
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        applyActivationPolicy()
        setupStatusItem()
        setupPopover()
        setupGlobalHotKeys()
        bindSettings()

        store.onSnapshotUpdated = { [weak self] snapshot in
            self?.updateStatusBar(snapshot: snapshot)
        }
        store.startMonitoring()

        if CommandLine.arguments.contains("--window") {
            openStandaloneWindow()
        } else {
            // Brief delay so the status item has attached to its menu bar window, then greet with popover
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                self?.showPopover(retryIfUnattached: true)
            }
        }
    }

    public func applicationWillTerminate(_ notification: Notification) {
        GlobalHotKeyManager.shared.unregister()
        store.stopMonitoring()
        removeEventMonitors()
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let window = standaloneWindow {
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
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
        // Disable auto-sizing constraint feedback so NSHostingController never fights NSPopover.contentSize
        // during Detailed <-> Compact <-> Preferences transitions.
        hosting.sizingOptions = []
        popover.contentViewController = hosting

        applyPopoverSize(
            layoutMode: store.settings.layoutMode,
            showPreferences: popoverUIState.showPreferences,
            hasUpdateBanner: store.updateManager.state.availableRelease != nil,
            hasCleanSummary: store.isCleanSummaryVisible
        )
        applyAppearance()
    }

    private func setupGlobalHotKeys() {
        let hotKeys = GlobalHotKeyManager.shared
        hotKeys.onTogglePanel = { [weak self] in
            guard let self else { return }
            if let window = self.standaloneWindow, window.isVisible && !window.isMiniaturized && window.isKeyWindow {
                window.orderOut(nil)
                self.standaloneWindow = nil
                self.applyActivationPolicy()
                self.syncUIVisibility()
            } else if let window = self.standaloneWindow {
                if window.isMiniaturized {
                    window.deminiaturize(nil)
                }
                window.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            } else {
                self.togglePopover()
            }
        }
        hotKeys.onSmartClean = { [weak self] in
            self?.store.triggerClean(mode: .smartClean)
        }
        hotKeys.setEnabled(store.settings.globalHotKeysEnabled)
    }

    private func bindSettings() {
        store.settings.$menuBarStyle
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.updateStatusBar(snapshot: self.store.snapshot)
            }
            .store(in: &cancellables)

        Publishers.CombineLatest(store.$isCleaning, store.$isUpdatingDeepPurgeAuth)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isCleaning, isUpdatingAuth in
                guard let self else { return }
                self.updateStatusBar(snapshot: self.store.snapshot)
                // Pin popover behavior while cleaning or authenticating so Touch ID / admin prompt doesn't dismiss it
                self.popover?.behavior = (isCleaning || isUpdatingAuth) ? .applicationDefined : .transient
            }
            .store(in: &cancellables)

        // Use explicit emitted values + main-queue delivery so @Published willSet never reads stale layoutMode/showPreferences!
        Publishers.CombineLatest4(
            store.settings.$layoutMode,
            popoverUIState.$showPreferences,
            store.updateManager.$state,
            store.$isCleanSummaryVisible
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] mode, showPrefs, updateState, showCleanSummary in
            self?.applyPopoverSize(
                layoutMode: mode,
                showPreferences: showPrefs,
                hasUpdateBanner: updateState.availableRelease != nil,
                hasCleanSummary: showCleanSummary
            )
        }
        .store(in: &cancellables)

        Publishers.CombineLatest4(
            store.settings.$layoutMode,
            standaloneUIState.$showPreferences,
            store.updateManager.$state,
            store.$isCleanSummaryVisible
        )
        .dropFirst()
        .receive(on: DispatchQueue.main)
        .sink { [weak self] mode, showPrefs, updateState, showCleanSummary in
            self?.resizeStandaloneWindowIfNeeded(
                layoutMode: mode,
                showPreferences: showPrefs,
                hasUpdateBanner: updateState.availableRelease != nil,
                hasCleanSummary: showCleanSummary,
                animated: true
            )
        }
        .store(in: &cancellables)

        store.settings.$theme
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.applyAppearance()
            }
            .store(in: &cancellables)

        store.settings.$showInDock
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.applyActivationPolicy()
            }
            .store(in: &cancellables)

        store.settings.$floatingWindowPinned
            .receive(on: DispatchQueue.main)
            .sink { [weak self] pinned in
                self?.standaloneWindow?.level = pinned ? .floating : .normal
            }
            .store(in: &cancellables)

        store.settings.$globalHotKeysEnabled
            .receive(on: DispatchQueue.main)
            .sink { enabled in
                GlobalHotKeyManager.shared.setEnabled(enabled)
            }
            .store(in: &cancellables)
    }

    private func applyActivationPolicy() {
        // Keep .regular while standaloneWindow exists (including when minimized to Dock!) so user can always restore it
        let shouldShowDock = store.settings.showInDock || (standaloneWindow != nil)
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

    private func applyPopoverSize(
        layoutMode: LayoutMode,
        showPreferences: Bool,
        hasUpdateBanner: Bool,
        hasCleanSummary: Bool
    ) {
        guard let popover else { return }
        let targetSize = PanelLayoutMetrics.popoverSize(
            layoutMode: layoutMode,
            showPreferences: showPreferences,
            hasUpdateBanner: hasUpdateBanner,
            hasCleanSummary: hasCleanSummary
        )
        guard popover.contentSize != targetSize else { return }

        if popover.isShown {
            // Snap NSPopover frame cleanly without arrow detachment or intermediate constraint jitter
            let wasAnimated = popover.animates
            popover.animates = false
            popover.contentSize = targetSize
            popover.contentViewController?.view.layoutSubtreeIfNeeded()
            DispatchQueue.main.async { [weak popover] in
                popover?.animates = wasAnimated
            }
        } else {
            popover.contentSize = targetSize
        }
    }

    private func resizeStandaloneWindowIfNeeded(
        layoutMode: LayoutMode,
        showPreferences: Bool,
        hasUpdateBanner: Bool,
        hasCleanSummary: Bool,
        animated: Bool
    ) {
        guard let window = standaloneWindow, !window.isMiniaturized else { return }
        let targetContentSize = PanelLayoutMetrics.standaloneWindowContentSize(
            layoutMode: layoutMode,
            showPreferences: showPreferences,
            hasUpdateBanner: hasUpdateBanner,
            hasCleanSummary: hasCleanSummary
        )

        if !showPreferences && layoutMode == .compact {
            window.minSize = NSSize(width: PanelLayoutMetrics.compactWidth, height: PanelLayoutMetrics.compactBaseHeight)
        } else {
            window.minSize = NSSize(width: 370, height: 520)
        }

        let targetFrameRect = window.frameRect(forContentRect: NSRect(origin: .zero, size: targetContentSize))
        let oldFrame = window.frame
        if abs(oldFrame.width - targetFrameRect.width) < 1 && abs(oldFrame.height - targetFrameRect.height) < 1 {
            return
        }

        // Pin top-center/top-left so shrinking to Compact pulls the bottom edge up cleanly toward the titlebar
        var newOriginX = oldFrame.midX - (targetFrameRect.width / 2.0)
        var newOriginY = oldFrame.maxY - targetFrameRect.height

        if let visibleScreen = (window.screen ?? NSScreen.main)?.visibleFrame {
            newOriginX = min(max(visibleScreen.minX + 8, newOriginX), visibleScreen.maxX - targetFrameRect.width - 8)
            newOriginY = min(max(visibleScreen.minY + 8, newOriginY), visibleScreen.maxY - targetFrameRect.height - 8)
        }

        let newFrame = NSRect(origin: NSPoint(x: newOriginX, y: newOriginY), size: targetFrameRect.size)
        window.setFrame(newFrame, display: true, animate: animated)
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
            if popover.isShown {
                closePopover()
            } else if CFAbsoluteTimeGetCurrent() - lastPopoverCloseTime < 0.22 {
                // AppKit's .transient behavior already dismissed the popover on leftMouseDown of this status-item click;
                // ignore the trailing leftMouseUp so it doesn't immediately pop back open!
                return
            } else {
                showPopover()
            }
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
        let windowActive = (standaloneWindow?.isVisible == true) && (standaloneWindow?.isMiniaturized == false)
        store.isUIVisible = (popover?.isShown == true) || windowActive
    }

    private func showPopover(retryIfUnattached: Bool = false) {
        guard let button = statusItem?.button else { return }
        guard let buttonWindow = button.window, buttonWindow.isVisible, button.bounds.width > 0 else {
            if retryIfUnattached {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                    self?.showPopover(retryIfUnattached: false)
                }
            }
            return
        }

        applyPopoverSize(
            layoutMode: store.settings.layoutMode,
            showPreferences: popoverUIState.showPreferences,
            hasUpdateBanner: store.updateManager.state.availableRelease != nil,
            hasCleanSummary: store.isCleanSummaryVisible
        )
        applyAppearance()
        store.refreshDeepPurgeAuthStatus()

        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        installEventMonitors()
        syncUIVisibility()
    }

    private func closePopover() {
        guard popover?.isShown == true else { return }
        popover.performClose(nil)
        lastPopoverCloseTime = CFAbsoluteTimeGetCurrent()
        removeEventMonitors()
        syncUIVisibility()
    }

    public func popoverDidClose(_ notification: Notification) {
        lastPopoverCloseTime = CFAbsoluteTimeGetCurrent()
        removeEventMonitors()
        syncUIVisibility()
    }

    private func installEventMonitors() {
        removeEventMonitors()
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.popover.isShown else { return }
                if self.store.isCleaning || self.store.isUpdatingDeepPurgeAuth {
                    return
                }
                // Do not dismiss behind active alert sheets or modal dialogs
                if NSApp.modalWindow != nil || (self.popover.contentViewController?.view.window?.sheets.isEmpty == false) {
                    return
                }
                // Ignore clicks directly on our own status bar item so handleStatusItemClick handles toggle cleanly
                if let btnWindow = self.statusItem?.button?.window,
                   btnWindow.frame.contains(NSEvent.mouseLocation) {
                    return
                }
                self.closePopover()
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            // Escape key closes preferences first, then closes popover when no alert sheet is open
            if event.keyCode == 53 && self.popover.isShown {
                if self.popover.contentViewController?.view.window?.sheets.isEmpty == false {
                    return event
                }
                if self.popoverUIState.showPreferences {
                    self.popoverUIState.showPreferences = false
                    return nil
                }
                if !self.store.isCleaning {
                    self.closePopover()
                    return nil
                }
            }
            return event
        }
    }

    private func removeEventMonitors() {
        if let monitor = globalMouseMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseMonitor = nil
        }
        if let keyMon = localKeyMonitor {
            NSEvent.removeMonitor(keyMon)
            localKeyMonitor = nil
        }
    }

    private func showContextMenu() {
        let strings = L10n(store.settings.language)
        let menu = NSMenu()

        let avail = ByteFormatter.format(store.snapshot.availableBytes, decimals: 2)
        let swapStr = store.snapshot.swap.usedBytes > 0
            ? " · Swap \(ByteFormatter.format(store.snapshot.swap.usedBytes, decimals: 1))"
            : ""
        let summaryTitle = "\(strings.availableLabel): \(avail) · \(strings.pressureLabel) \(store.snapshot.pressurePercent)%\(swapStr)"
        let summaryItem = NSMenuItem(title: summaryTitle, action: nil, keyEquivalent: "")
        summaryItem.isEnabled = false
        menu.addItem(summaryItem)
        menu.addItem(.separator())

        let openItem = NSMenuItem(title: strings.openDashboard, action: #selector(menuOpenPopover), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        let smartItem = NSMenuItem(title: "\(strings.smartClean) (⌥⌘K)", action: #selector(menuSmartClean), keyEquivalent: "k")
        smartItem.target = self
        menu.addItem(smartItem)

        let quickItem = NSMenuItem(title: strings.quickRefresh, action: #selector(menuQuickRefresh), keyEquivalent: "r")
        quickItem.target = self
        menu.addItem(quickItem)

        let deepItem = NSMenuItem(title: strings.deepPurge, action: #selector(menuDeepPurge), keyEquivalent: "")
        deepItem.target = self
        menu.addItem(deepItem)

        // Top 3 Memory Hogs quick submenu
        let topHogs = store.appGroups.filter { !$0.isProtectedSystemProcess }.prefix(3)
        if !topHogs.isEmpty {
            let hogsRoot = NSMenuItem(title: strings.topMemoryHogsMenu, action: nil, keyEquivalent: "")
            let hogsSubmenu = NSMenu()
            for hog in topHogs {
                let mem = ByteFormatter.format(hog.totalMemoryBytes, decimals: 1)
                let appItem = NSMenuItem(title: "\(hog.name) — \(mem)", action: nil, keyEquivalent: "")
                let actionMenu = NSMenu()

                if hog.isUserApplication {
                    let act = NSMenuItem(title: strings.activateApp, action: #selector(menuActivateHog(_:)), keyEquivalent: "")
                    act.target = self
                    act.tag = Int(hog.primaryPid)
                    actionMenu.addItem(act)
                }

                if hog.canRestartApp, let path = hog.appBundlePath {
                    let restart = NSMenuItem(title: strings.restartApp, action: #selector(menuRestartHog(_:)), keyEquivalent: "")
                    restart.target = self
                    restart.representedObject = [
                        "pid": hog.primaryPid,
                        "name": hog.name,
                        "path": path
                    ] as [String: Any]
                    actionMenu.addItem(restart)
                }

                let quit = NSMenuItem(title: strings.quit, action: #selector(menuQuitHog(_:)), keyEquivalent: "")
                quit.target = self
                quit.tag = Int(hog.primaryPid)
                actionMenu.addItem(quit)

                appItem.submenu = actionMenu
                hogsSubmenu.addItem(appItem)
            }
            hogsRoot.submenu = hogsSubmenu
            menu.addItem(hogsRoot)
        }

        menu.addItem(.separator())

        let modeTitle = store.settings.layoutMode == .detailed ? strings.switchToCompact : strings.switchToDetailed
        let modeItem = NSMenuItem(title: modeTitle, action: #selector(menuToggleLayout), keyEquivalent: "")
        modeItem.target = self
        menu.addItem(modeItem)

        let windowItem = NSMenuItem(title: strings.popOutWindow, action: #selector(menuOpenWindow), keyEquivalent: "w")
        windowItem.target = self
        menu.addItem(windowItem)

        let copyDiagItem = NSMenuItem(title: strings.copyDiagnosticReport, action: #selector(menuCopyDiagnostics), keyEquivalent: "c")
        copyDiagItem.target = self
        menu.addItem(copyDiagItem)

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
    @objc private func menuSmartClean() { store.triggerClean(mode: .smartClean) }
    @objc private func menuQuickRefresh() { store.triggerClean(mode: .quickRefresh) }
    @objc private func menuDeepPurge() {
        if store.isPasswordlessDeepPurgeEnabled {
            store.triggerClean(mode: .deepPurge)
        } else {
            store.triggerClean(mode: .deepPurge, authorizePasswordlessFirst: true)
        }
    }
    @objc private func menuActivateHog(_ sender: NSMenuItem) {
        store.activateApp(pid: Int32(sender.tag))
    }
    @objc private func menuRestartHog(_ sender: NSMenuItem) {
        guard let info = sender.representedObject as? [String: Any],
              let pid = info["pid"] as? Int32,
              let name = info["name"] as? String,
              let path = info["path"] as? String else { return }
        store.restartApp(pid: pid, name: name, appBundlePath: path)
    }
    @objc private func menuQuitHog(_ sender: NSMenuItem) {
        store.quitApp(pid: Int32(sender.tag))
    }
    @objc private func menuToggleLayout() {
        store.settings.layoutMode = store.settings.layoutMode == .detailed ? .compact : .detailed
    }
    @objc private func menuOpenWindow() { openStandaloneWindow() }
    @objc private func menuCopyDiagnostics() { store.copySystemDiagnosticReport() }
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
            if existing.isMiniaturized {
                existing.deminiaturize(nil)
            }
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            applyActivationPolicy()
            syncUIVisibility()
            return
        }

        let initialSize = PanelLayoutMetrics.standaloneWindowContentSize(
            layoutMode: store.settings.layoutMode,
            showPreferences: standaloneUIState.showPreferences,
            hasUpdateBanner: store.updateManager.state.availableRelease != nil,
            hasCleanSummary: store.isCleanSummaryVisible
        )
        let contentRect = NSRect(origin: .zero, size: initialSize)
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
        window.minSize = store.settings.layoutMode == .compact
            ? NSSize(width: PanelLayoutMetrics.compactWidth, height: PanelLayoutMetrics.compactBaseHeight)
            : NSSize(width: 370, height: 520)
        window.maxSize = NSSize(width: 600, height: 980)
        window.delegate = self
        window.level = store.settings.floatingWindowPinned ? .floating : .normal
        window.appearance = store.settings.theme.nsAppearance

        let rootView = StandaloneWindowContainerView(
            store: store,
            uiState: standaloneUIState,
            onQuitApp: { NSApp.terminate(nil) }
        )
        let hosting = NSHostingController(rootView: rootView)
        hosting.sizingOptions = []
        window.contentViewController = hosting
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        self.standaloneWindow = window
        applyActivationPolicy()
        syncUIVisibility()
    }

    public func windowDidMiniaturize(_ notification: Notification) {
        if (notification.object as? NSWindow) == standaloneWindow {
            syncUIVisibility()
        }
    }

    public func windowDidDeminiaturize(_ notification: Notification) {
        if (notification.object as? NSWindow) == standaloneWindow {
            syncUIVisibility()
        }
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
private final class PanelUIState: ObservableObject {
    @Published var showPreferences: Bool = false
}

private struct PopoverContainerView: View {
    @ObservedObject var store: MemoryStore
    @ObservedObject var uiState: PanelUIState
    let onPopOutWindow: () -> Void
    let onQuitApp: () -> Void

    private var targetSize: NSSize {
        PanelLayoutMetrics.popoverSize(
            layoutMode: store.settings.layoutMode,
            showPreferences: uiState.showPreferences,
            hasUpdateBanner: store.updateManager.state.availableRelease != nil,
            hasCleanSummary: store.isCleanSummaryVisible
        )
    }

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
        .frame(width: targetSize.width, height: targetSize.height)
    }
}

private struct StandaloneWindowContainerView: View {
    @ObservedObject var store: MemoryStore
    @ObservedObject var uiState: PanelUIState
    let onQuitApp: () -> Void

    var body: some View {
        ZStack {
            VisualEffectBlurView(material: .hudWindow, blendingMode: .behindWindow)
                .ignoresSafeArea()
            DashboardView(
                store: store,
                isStandaloneWindow: true,
                showPreferences: $uiState.showPreferences,
                onPopOutWindow: {},
                onQuitApp: onQuitApp
            )
            .padding(.top, 22) // Clear native traffic light buttons cleanly
        }
        .frame(minWidth: PanelLayoutMetrics.compactWidth, minHeight: PanelLayoutMetrics.compactBaseHeight)
    }
}
