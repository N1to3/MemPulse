import SwiftUI

public struct ActionBarView: View {
    @ObservedObject var store: MemoryStore
    var compact: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @ViewState private var hoverQuick = false
    @ViewState private var hoverDeep = false
    @ViewState private var showDeepPurgeSetupAlert = false

    public init(store: MemoryStore, compact: Bool = false) {
        self.store = store
        self.compact = compact
    }

    private var strings: L10n { L10n(store.settings.language) }

    public var body: some View {
        HStack(spacing: 8) {
            // Primary Quick Refresh button
            Button {
                if store.isCleaning {
                    store.cancelClean()
                } else {
                    store.triggerClean(mode: .quickRefresh)
                }
            } label: {
                ZStack {
                    // Animated progress fill when cleaning
                    if store.isCleaning && store.cleaningMode == .quickRefresh {
                        GeometryReader { geo in
                            LinearGradient(
                                colors: [ThemePalette.accentStart, ThemePalette.cachedFiles],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: geo.size.width * CGFloat(max(0.08, store.cleanProgress)))
                            .animation(.easeInOut(duration: 0.2), value: store.cleanProgress)
                        }
                    } else {
                        LinearGradient(
                            colors: [ThemePalette.accentStart, ThemePalette.accentEnd],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .opacity(hoverQuick ? 1.0 : 0.92)
                    }

                    HStack(spacing: 6) {
                        if store.isCleaning && store.cleaningMode == .quickRefresh {
                            ProgressView()
                                .controlSize(.small)
                                .colorInvert()
                                .brightness(1)
                                .scaleEffect(0.75)
                            Text(strings.refreshing)
                                .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .opacity(0.8)
                        } else {
                            Image(systemName: "sparkles")
                                .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))
                            Text(strings.quickRefresh)
                                .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                }
                .frame(maxWidth: .infinity)
                .frame(height: compact ? 32 : 35)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .shadow(color: ThemePalette.accentStart.opacity(hoverQuick ? 0.35 : 0.2), radius: hoverQuick ? 8 : 4, y: 2)
            }
            .buttonStyle(.plain)
            .disabled(store.isCleaning && store.cleaningMode == .deepPurge)
            .onHover { hoverQuick = $0 }

            // Secondary Deep Purge button
            Button {
                if store.isPasswordlessDeepPurgeEnabled {
                    store.triggerClean(mode: .deepPurge)
                } else {
                    showDeepPurgeSetupAlert = true
                }
            } label: {
                HStack(spacing: 5) {
                    if store.isCleaning && store.cleaningMode == .deepPurge {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.72)
                        Text(compact ? "..." : strings.deepPurging)
                            .font(.system(size: compact ? 11 : 12, weight: .semibold))
                            .lineLimit(1)
                    } else {
                        Image(systemName: store.isPasswordlessDeepPurgeEnabled ? "checkmark.shield.fill" : "bolt.shield.fill")
                            .font(.system(size: compact ? 11 : 11.5, weight: .semibold))
                            .foregroundStyle(
                                store.isPasswordlessDeepPurgeEnabled
                                    ? ThemePalette.pressureColor(.normal)
                                    : ThemePalette.wiredMemory
                            )
                        Text(strings.deepPurge)
                            .font(.system(size: compact ? 11 : 12, weight: .semibold))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, compact ? 10 : 12)
                .frame(height: compact ? 32 : 35)
                .background {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            colorScheme == .dark
                                ? Color.white.opacity(hoverDeep ? 0.12 : 0.075)
                                : Color.black.opacity(hoverDeep ? 0.08 : 0.048)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(
                                    colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.09),
                                    lineWidth: 0.8
                                )
                        }
                }
            }
            .buttonStyle(.plain)
            .disabled(store.isCleaning)
            .help(store.isPasswordlessDeepPurgeEnabled ? strings.deepPurgePasswordlessTooltip : strings.deepPurgeTooltip)
            .onHover { hoverDeep = $0 }
        }
        .alert(strings.deepPurgeSetupTitle, isPresented: $showDeepPurgeSetupAlert) {
            Button(strings.authorizeAndPurge) {
                store.triggerClean(mode: .deepPurge, authorizePasswordlessFirst: true)
            }
            Button(strings.purgeOnceOnly) {
                store.triggerClean(mode: .deepPurge, authorizePasswordlessFirst: false)
            }
            Button(strings.cancel, role: .cancel) {}
        } message: {
            Text(strings.deepPurgeSetupMessage)
        }
    }
}
