import SwiftUI

public enum DashboardTab: String, CaseIterable, Identifiable {
    case memoryHogs
    case inactiveApps

    public var id: String { rawValue }
}

public struct DashboardView: View {
    @ObservedObject var store: MemoryStore
    public let isStandaloneWindow: Bool
    @Binding public var showPreferences: Bool
    public let onPopOutWindow: () -> Void
    public let onQuitApp: () -> Void

    @ViewState private var selectedTab: DashboardTab = .memoryHogs
    @Environment(\.colorScheme) private var colorScheme

    public init(
        store: MemoryStore,
        isStandaloneWindow: Bool = false,
        showPreferences: Binding<Bool> = .constant(false),
        onPopOutWindow: @escaping () -> Void = {},
        onQuitApp: @escaping () -> Void = {}
    ) {
        self.store = store
        self.isStandaloneWindow = isStandaloneWindow
        self._showPreferences = showPreferences
        self.onPopOutWindow = onPopOutWindow
        self.onQuitApp = onQuitApp
    }

    private var strings: L10n { L10n(store.settings.language) }

    public var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 9) {
                headerBar

                if !showPreferences, let release = store.updateManager.state.availableRelease {
                    updateAvailableBanner(release: release)
                }

                if showPreferences {
                    PreferencesView(store: store) {
                        showPreferences = false
                    }
                } else if store.settings.layoutMode == .compact {
                    CompactDashboardView(store: store)
                } else {
                    detailedContent
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, isStandaloneWindow ? 6 : 11)
            .padding(.bottom, 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            // Floating toast overlay
            if let toast = store.toastMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12.5))
                        .foregroundStyle(ThemePalette.pressureColor(.normal))
                    Text(toast)
                        .font(.system(size: 11.5, weight: .semibold))
                        .lineLimit(2)
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background {
                    Capsule()
                        .fill(.ultraThickMaterial)
                        .overlay {
                            Capsule()
                                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8)
                        }
                        .shadow(color: Color.black.opacity(0.2), radius: 10, y: 4)
                }
                .padding(.bottom, 14)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: store.toastMessage)
        .preferredColorScheme(preferredScheme)
    }

    private var preferredScheme: ColorScheme? {
        switch store.settings.theme {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    private var headerBar: some View {
        HStack(spacing: 6) {
            if showPreferences {
                Button {
                    showPreferences = false
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text(strings.backToDashboard)
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(ThemePalette.appMemory)
                }
                .buttonStyle(.plain)

                Spacer()

                Text(strings.preferences)
                    .font(.system(size: 13, weight: .bold))

                Spacer()
                Spacer().frame(width: 48)
            } else {
                // Brand emblem + physical RAM pill
                HStack(spacing: 7) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [ThemePalette.accentStart, ThemePalette.accentEnd],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 24, height: 24)
                            .shadow(color: ThemePalette.accentStart.opacity(0.25), radius: 3, y: 1)
                        Image(systemName: "memorychip.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white)
                    }

                    HStack(spacing: 5) {
                        Text(strings.appName)
                            .font(.system(size: 13.5, weight: .bold, design: .rounded))
                            .lineLimit(1)
                        Text(totalRAMBadge)
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.primary.opacity(0.08)))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                // Toolbar controls
                HStack(spacing: 2) {
                    // Copy Privacy-Safe Diagnostic Snapshot
                    Button {
                        store.copySystemDiagnosticReport()
                    } label: {
                        Image(systemName: "doc.on.clipboard")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(SubtleIconButtonStyle())
                    .help(strings.copyDiagnosticReport)

                    // Compact / Detailed toggle
                    Button {
                        store.settings.layoutMode = store.settings.layoutMode == .detailed ? .compact : .detailed
                    } label: {
                        Image(systemName: store.settings.layoutMode == .detailed
                              ? "rectangle.compress.vertical"
                              : "rectangle.expand.vertical")
                            .font(.system(size: 12.5, weight: .medium))
                    }
                    .buttonStyle(SubtleIconButtonStyle(isActive: store.settings.layoutMode == .compact))
                    .help(store.settings.layoutMode == .detailed ? strings.compactMode : strings.detailedMode)

                    // Pop out or Pin on Top
                    if isStandaloneWindow {
                        Button {
                            store.settings.floatingWindowPinned.toggle()
                        } label: {
                            Image(systemName: store.settings.floatingWindowPinned ? "pin.fill" : "pin")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(SubtleIconButtonStyle(isActive: store.settings.floatingWindowPinned))
                        .help(strings.pinOnTop)
                    } else {
                        Button(action: onPopOutWindow) {
                            Image(systemName: "macwindow.badge.plus")
                                .font(.system(size: 12.5, weight: .medium))
                        }
                        .buttonStyle(SubtleIconButtonStyle())
                        .help(strings.popOutWindow)
                    }

                    // Preferences (shows subtle dot when an update is available)
                    Button {
                        showPreferences = true
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 12.5, weight: .medium))
                            if store.updateManager.state.availableRelease != nil {
                                Circle()
                                    .fill(ThemePalette.appMemory)
                                    .frame(width: 6, height: 6)
                                    .offset(x: 3, y: -2)
                            }
                        }
                    }
                    .buttonStyle(SubtleIconButtonStyle())
                    .help(strings.preferences)

                    // Quit
                    if !isStandaloneWindow {
                        Button(action: onQuitApp) {
                            Image(systemName: "power")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(SubtleIconButtonStyle())
                        .help(strings.quitApp)
                    }
                }
            }
        }
        .frame(height: 28)
    }

    private var detailedContent: some View {
        VStack(spacing: 9) {
            // Hero Ring Gauge + Interactive Live Sparkline Card
            HStack(spacing: 14) {
                MemoryRingGaugeView(
                    snapshot: store.snapshot,
                    isCleaning: store.isCleaning,
                    cleanStage: store.cleanStage,
                    cleanProgress: store.cleanProgress,
                    displayMetric: store.settings.gaugeMetric,
                    language: store.settings.language,
                    size: 116,
                    onToggleMetric: {
                        store.settings.gaugeMetric = store.settings.gaugeMetric.next
                    }
                )

                MemorySparklineView(
                    history: store.history,
                    snapshot: store.snapshot,
                    language: store.settings.language
                )
            }
            .glassCard(cornerRadius: 14, padding: 11)

            // Memory Breakdown Bar + 5 Interactive Tiles + Caption
            MemoryBreakdownView(
                snapshot: store.snapshot,
                language: store.settings.language,
                compact: false
            )
            .glassCard(cornerRadius: 13, padding: 10)

            // Action Bar: Smart Clean + Deep Purge + Post-Clean Analytics Strip
            ActionBarView(store: store, compact: false)

            // Contextual Smart Memory Advisor Banner (only appears when actionable)
            if let advice = store.visibleAdvice {
                smartAdvisorCard(advice)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // Bottom tabbed panel: Memory Hogs / Inactive Apps
            VStack(spacing: 8) {
                let growingCount = store.appGroups.filter { $0.isRapidlyGrowing && !$0.isProtectedSystemProcess }.count
                HStack(spacing: 4) {
                    tabButton(
                        title: strings.memoryHogsTab,
                        icon: "flame.fill",
                        badgeCount: growingCount > 0 ? growingCount : nil,
                        badgeColor: ThemePalette.swapMemory,
                        isSelected: selectedTab == .memoryHogs
                    ) {
                        selectedTab = .memoryHogs
                    }

                    tabButton(
                        title: strings.inactiveAppsTab,
                        icon: "moon.zzz.fill",
                        badgeCount: store.flaggedIdleApps.isEmpty ? nil : store.flaggedIdleApps.count,
                        badgeColor: ThemePalette.wiredMemory,
                        isSelected: selectedTab == .inactiveApps
                    ) {
                        selectedTab = .inactiveApps
                    }
                }
                .padding(3)
                .background {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(colorScheme == .dark ? Color.white.opacity(0.055) : Color.black.opacity(0.04))
                }

                if selectedTab == .memoryHogs {
                    ProcessListView(store: store)
                } else {
                    InactiveAppsView(store: store)
                }
            }
            .glassCard(cornerRadius: 13, padding: 10)
            .frame(maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func smartAdvisorCard(_ advice: MemoryAdvice) -> some View {
        let tint = adviceColor(advice.severity)
        HStack(spacing: 8) {
            Image(systemName: advice.icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
                .background(Circle().fill(tint.opacity(0.15)))

            VStack(alignment: .leading, spacing: 1.5) {
                Text(advice.title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Text(advice.subtitle)
                    .font(.system(size: 9.8))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
            }

            Spacer(minLength: 4)

            if let actionTitle = advice.actionTitle, advice.action != nil {
                Button {
                    store.executeAdvice(advice)
                } label: {
                    Text(actionTitle)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(Capsule().fill(tint))
                }
                .buttonStyle(.plain)
            }

            if advice.severity != .critical {
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        store.dismissCurrentAdvice()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 16, height: 16)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(tint.opacity(colorScheme == .dark ? 0.13 : 0.08))
                .overlay {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(tint.opacity(0.28), lineWidth: 0.8)
                }
        }
    }

    private func adviceColor(_ severity: MemoryAdviceSeverity) -> Color {
        switch severity {
        case .info: return ThemePalette.appMemory
        case .opportunity: return ThemePalette.cachedFiles
        case .warning: return ThemePalette.wiredMemory
        case .critical: return ThemePalette.swapMemory
        }
    }

    private func tabButton(
        title: String,
        icon: String,
        badgeCount: Int?,
        badgeColor: Color,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(isSelected ? ThemePalette.appMemory : .secondary)
                Text(title)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                if let badgeCount, badgeCount > 0 {
                    Text("\(badgeCount)")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(badgeColor))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5.5)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(colorScheme == .dark ? Color.white.opacity(0.12) : Color.white)
                        .shadow(color: Color.black.opacity(0.08), radius: 2, y: 1)
                }
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func updateAvailableBanner(release: GitHubReleaseInfo) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(ThemePalette.appMemory)

            VStack(alignment: .leading, spacing: 2) {
                Text(strings.newVersionAvailable(release.version.description))
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)

                switch store.updateManager.state {
                case .downloading(_, let progress):
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                        .tint(ThemePalette.appMemory)
                        .frame(height: 4)
                case .verifying:
                    Text(strings.verifyingUpdate)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                case .installing:
                    Text(strings.installingUpdate)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                default:
                    if !release.notes.isEmpty {
                        Text(release.notes.components(separatedBy: .newlines).first ?? "")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 4)

            if !store.updateManager.state.isBusy {
                Button {
                    store.updateManager.downloadAndInstall(release, language: store.settings.language)
                } label: {
                    Text(strings.oneClickUpdate)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(ThemePalette.appMemory))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(ThemePalette.appMemory.opacity(colorScheme == .dark ? 0.16 : 0.10))
                .overlay {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(ThemePalette.appMemory.opacity(0.32), lineWidth: 0.8)
                }
        }
    }

    private var totalRAMBadge: String {
        let gb = Int((Double(store.snapshot.totalBytes) / (1024.0 * 1024.0 * 1024.0)).rounded())
        return "\(gb) GB"
    }
}
