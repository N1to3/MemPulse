import SwiftUI

public struct PreferencesView: View {
    @ObservedObject var store: MemoryStore
    @ObservedObject var settings: AppSettings
    let onBack: () -> Void

    public init(store: MemoryStore, onBack: @escaping () -> Void) {
        self.store = store
        self.settings = store.settings
        self.onBack = onBack
    }

    private var strings: L10n { L10n(settings.language) }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                // Section 1: Menu bar, appearance & shortcuts
                sectionHeader(strings.sectionMenuBar, icon: "menubar.rectangle")

                VStack(spacing: 10) {
                    settingRow(label: strings.menuBarStyleLabel) {
                        Picker("", selection: $settings.menuBarStyle) {
                            ForEach(MenuBarStyle.allCases) { style in
                                Text(strings.menuBarStyleName(style)).tag(style)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(width: 196)
                    }

                    Divider().opacity(0.4)

                    settingRow(label: strings.themeLabel) {
                        Picker("", selection: $settings.theme) {
                            ForEach(AppTheme.allCases) { theme in
                                Text(strings.themeName(theme)).tag(theme)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 196)
                    }

                    Divider().opacity(0.4)

                    settingRow(label: strings.languageLabel) {
                        Picker("", selection: $settings.language) {
                            Text("简体中文").tag(AppLanguage.chinese)
                            Text("English").tag(AppLanguage.english)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 156)
                    }

                    Divider().opacity(0.4)

                    settingRow(label: strings.refreshIntervalLabel) {
                        Picker("", selection: $settings.refreshInterval) {
                            Text("1s").tag(1.0)
                            Text("2s").tag(2.0)
                            Text("3s").tag(3.0)
                            Text("5s").tag(5.0)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 168)
                    }

                    Divider().opacity(0.4)

                    settingRow(label: strings.globalHotKeysLabel) {
                        Toggle("", isOn: $settings.globalHotKeysEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

                    Divider().opacity(0.4)

                    settingRow(label: strings.showInDockLabel) {
                        Toggle("", isOn: $settings.showInDock)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

                    Divider().opacity(0.4)

                    settingRow(label: strings.launchAtLoginLabel) {
                        Toggle("", isOn: $settings.launchAtLogin)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                }
                .glassCard(cornerRadius: 12, padding: 11)

                // Section 2: Smart Cleaning & Alerts
                sectionHeader(strings.sectionAutomation, icon: "bolt.badge.automatic.fill")

                VStack(spacing: 10) {
                    settingRow(label: strings.passwordlessPurgeLabel) {
                        HStack(spacing: 8) {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(
                                        store.isPasswordlessDeepPurgeEnabled
                                            ? ThemePalette.pressureColor(.normal)
                                            : Color.secondary.opacity(0.45)
                                    )
                                    .frame(width: 6, height: 6)
                                Text(store.isPasswordlessDeepPurgeEnabled ? strings.passwordlessStatusOn : strings.passwordlessStatusOff)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(
                                        store.isPasswordlessDeepPurgeEnabled
                                            ? ThemePalette.pressureColor(.normal)
                                            : .secondary
                                    )
                            }

                            if store.isUpdatingDeepPurgeAuth {
                                ProgressView()
                                    .controlSize(.small)
                                    .scaleEffect(0.7)
                            } else {
                                Button {
                                    store.setPasswordlessDeepPurge(enabled: !store.isPasswordlessDeepPurgeEnabled)
                                } label: {
                                    Text(store.isPasswordlessDeepPurgeEnabled ? strings.revokeNow : strings.enableNow)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(store.isPasswordlessDeepPurgeEnabled ? Color.secondary : Color.white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background {
                                            Capsule()
                                                .fill(
                                                    store.isPasswordlessDeepPurgeEnabled
                                                        ? Color.primary.opacity(0.09)
                                                        : ThemePalette.appMemory
                                                )
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Divider().opacity(0.4)

                    settingRow(label: strings.smartCleanIdleLabel) {
                        Toggle("", isOn: $settings.smartCleanIncludeIdleApps)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

                    Divider().opacity(0.4)

                    settingRow(label: strings.autoCleanLabel) {
                        Toggle("", isOn: $settings.autoCleanEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

                    if settings.autoCleanEnabled {
                        VStack(spacing: 4) {
                            HStack {
                                Text(strings.autoCleanThresholdLabel)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(String(format: "%.1f GB", settings.autoCleanThresholdGB))
                                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(ThemePalette.appMemory)
                            }
                            Slider(value: $settings.autoCleanThresholdGB, in: 1.0...6.0, step: 0.5)
                                .controlSize(.small)
                        }
                        .padding(.top, 2)
                    }

                    Divider().opacity(0.4)

                    settingRow(label: strings.lowMemoryAlertLabel) {
                        Toggle("", isOn: $settings.lowMemoryAlertEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

                    Divider().opacity(0.4)

                    settingRow(label: strings.idleAlertLabel) {
                        Toggle("", isOn: $settings.idleAlertEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

                    Divider().opacity(0.4)

                    settingRow(label: strings.idleThresholdLabel) {
                        Picker("", selection: $settings.idleThresholdMinutes) {
                            Text("5m").tag(5)
                            Text("15m").tag(15)
                            Text("30m").tag(30)
                            Text("60m").tag(60)
                            Text("2h").tag(120)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 222)
                    }
                }
                .glassCard(cornerRadius: 12, padding: 11)

                // Section 3: Version & Built-in One-Click Updates
                sectionHeader(strings.sectionUpdates, icon: "arrow.triangle.2.circlepath.circle.fill")

                VStack(spacing: 10) {
                    settingRow(label: strings.currentVersionLabel) {
                        HStack(spacing: 8) {
                            Text("v\(store.updateManager.currentVersionString)")
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)

                            updateActionControl
                        }
                    }

                    updateStatusDetailView

                    Divider().opacity(0.4)

                    settingRow(label: strings.autoCheckUpdatesLabel) {
                        Toggle("", isOn: $settings.autoCheckUpdates)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                }
                .glassCard(cornerRadius: 12, padding: 11)

                // Footer actions
                HStack {
                    Text("MemPulse v\(store.updateManager.currentVersionString) · Native macOS")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                    Spacer()
                    if store.updateManager.isConfigured {
                        Button(strings.openGitHubRepo) {
                            store.updateManager.openRepositoryPage()
                        }
                        .font(.system(size: 11, weight: .medium))
                        .buttonStyle(.link)
                    }
                    Button(strings.resetDefaults) {
                        withAnimation {
                            settings.resetDefaults()
                        }
                    }
                    .font(.system(size: 11, weight: .medium))
                    .buttonStyle(.link)
                }
                .padding(.horizontal, 4)
                .padding(.top, 2)
            }
            .padding(.bottom, 6)
        }
        .scrollIndicators(.automatic)
    }

    @ViewBuilder
    private var updateActionControl: some View {
        switch store.updateManager.state {
        case .checking:
            HStack(spacing: 5) {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.7)
                Text(strings.checkingUpdates)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
        case .available(let release):
            Button {
                store.updateManager.downloadAndInstall(release, language: settings.language)
            } label: {
                Text("\(strings.oneClickUpdate) v\(release.version.description)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(ThemePalette.appMemory))
            }
            .buttonStyle(.plain)
        case .downloading(_, let progress):
            Text("\(Int((progress * 100).rounded()))%")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(ThemePalette.appMemory)
        case .verifying, .installing:
            ProgressView()
                .controlSize(.small)
                .scaleEffect(0.72)
        default:
            Button {
                Task {
                    await store.updateManager.checkForUpdates(silent: false, language: settings.language)
                }
            } label: {
                Text(strings.checkForUpdates)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.primary.opacity(0.09)))
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var updateStatusDetailView: some View {
        switch store.updateManager.state {
        case .upToDate:
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(ThemePalette.pressureColor(.normal))
                Text(strings.alreadyUpToDate)
                    .font(.system(size: 11))
                    .foregroundStyle(ThemePalette.pressureColor(.normal))
                Spacer()
            }
        case .available(let release):
            HStack {
                Text(strings.newVersionAvailable(release.version.description))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ThemePalette.appMemory)
                Spacer()
                Button(strings.viewReleaseNotes) {
                    store.updateManager.openReleasePage(release)
                }
                .font(.system(size: 10.5))
                .buttonStyle(.link)
            }
        case .downloading(_, let progress):
            VStack(alignment: .leading, spacing: 4) {
                Text(strings.downloadingUpdate)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .tint(ThemePalette.appMemory)
            }
        case .verifying:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small).scaleEffect(0.65)
                Text(strings.verifyingUpdate)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Spacer()
            }
        case .installing:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small).scaleEffect(0.65)
                Text(strings.installingUpdate)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Spacer()
            }
        case .error(let msg):
            HStack(spacing: 5) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(ThemePalette.wiredMemory)
                Text(msg)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Spacer()
            }
        case .idle, .checking:
            EmptyView()
        }
    }

    private func sectionHeader(_ title: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ThemePalette.appMemory)
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
    }

    private func settingRow<Control: View>(label: String, @ViewBuilder control: () -> Control) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.86)
            Spacer(minLength: 8)
            control()
        }
    }
}
