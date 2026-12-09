import SwiftUI

public struct InactiveAppsView: View {
    @ObservedObject var store: MemoryStore
    @Environment(\.colorScheme) private var colorScheme

    public init(store: MemoryStore) {
        self.store = store
    }

    private var strings: L10n { L10n(store.settings.language) }

    public var body: some View {
        VStack(spacing: 8) {
            // Flagged idle summary banner
            let flagged = store.flaggedIdleApps
            if !flagged.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "moon.zzz.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(ThemePalette.wiredMemory)

                    Text(
                        strings.idleSummary(
                            count: flagged.count,
                            bytes: store.flaggedIdleMemoryBytes,
                            minutes: store.settings.idleThresholdMinutes
                        )
                    )
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(2)

                    Spacer(minLength: 4)

                    Button {
                        store.quitAllIdleApps()
                    } label: {
                        Text(strings.quitAllIdle)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(ThemePalette.wiredMemory))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(ThemePalette.wiredMemory.opacity(colorScheme == .dark ? 0.16 : 0.11))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(ThemePalette.wiredMemory.opacity(0.32), lineWidth: 0.8)
                        }
                }
            }

            if store.idleApps.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(ThemePalette.pressureColor(.normal))
                    Text(strings.noInactiveApps)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
            } else {
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(store.idleApps) { app in
                            IdleAppRowView(
                                app: app,
                                language: store.settings.language,
                                strings: strings,
                                onToggleWhitelist: {
                                    store.settings.toggleWhitelist(bundleIdentifier: app.bundleIdentifier)
                                },
                                onQuit: {
                                    store.quitApp(pid: app.pid)
                                }
                            )
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.automatic)
            }
        }
    }
}

private struct IdleAppRowView: View {
    let app: IdleAppInfo
    let language: AppLanguage
    let strings: L10n
    let onToggleWhitelist: () -> Void
    let onQuit: () -> Void

    @ViewState private var isHovering = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: AppIconCache.shared.icon(forAppBundlePath: app.appBundlePath))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 22, height: 22)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(app.name)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)

                    if app.isOverThreshold {
                        Text(strings.idleFlaggedBadge)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(ThemePalette.wiredMemory)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(ThemePalette.wiredMemory.opacity(0.16)))
                    } else if app.isWhitelisted {
                        Text(strings.whitelistedBadge)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.primary.opacity(0.08)))
                    }
                }

                HStack(spacing: 4) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 5.5, height: 5.5)
                    if app.isActive {
                        Text(strings.activeNow)
                            .font(.system(size: 10))
                            .foregroundStyle(ThemePalette.pressureColor(.normal))
                    } else {
                        Text(strings.idlePrefix + ByteFormatter.formatDuration(app.idleSeconds, language: language))
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer(minLength: 4)

            if isHovering {
                HStack(spacing: 5) {
                    Button(action: onToggleWhitelist) {
                        Image(systemName: app.isWhitelisted ? "shield.fill" : "shield")
                            .font(.system(size: 11.5))
                            .foregroundStyle(app.isWhitelisted ? ThemePalette.appMemory : .secondary)
                            .frame(width: 24, height: 22)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .help(app.isWhitelisted ? strings.removeWhitelist : strings.addWhitelist)

                    if !app.isActive && app.bundleIdentifier != "com.apple.finder" {
                        Button(action: onQuit) {
                            Text(strings.quit)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(app.isOverThreshold ? ThemePalette.wiredMemory : ThemePalette.appMemory))
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                Text(ByteFormatter.format(app.memoryBytes, decimals: 1))
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(
                    isHovering
                        ? (colorScheme == .dark ? Color.white.opacity(0.065) : Color.black.opacity(0.045))
                        : (app.isOverThreshold ? ThemePalette.wiredMemory.opacity(0.06) : Color.clear)
                )
        }
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovering = hovering
            }
        }
    }

    private var statusDotColor: Color {
        if app.isActive {
            return ThemePalette.pressureColor(.normal)
        } else if app.isOverThreshold {
            return ThemePalette.wiredMemory
        } else {
            return Color.secondary.opacity(0.45)
        }
    }
}
