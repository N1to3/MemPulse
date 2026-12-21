import SwiftUI

public struct ActionBarView: View {
    @ObservedObject var store: MemoryStore
    var compact: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @ViewState private var hoverSmart = false
    @ViewState private var hoverDeep = false
    @ViewState private var showDeepPurgeSetupAlert = false

    public init(store: MemoryStore, compact: Bool = false) {
        self.store = store
        self.compact = compact
    }

    private var strings: L10n { L10n(store.settings.language) }

    public var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                // Primary Adaptive Smart Clean button
                Button {
                    if store.isCleaning {
                        store.cancelClean()
                    } else {
                        store.triggerClean(mode: .smartClean)
                    }
                } label: {
                    ZStack {
                        if store.isCleaning && store.cleaningMode != .deepPurge {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.black.opacity(0.24))
                            GeometryReader { geo in
                                LinearGradient(
                                    colors: [ThemePalette.accentStart, ThemePalette.cachedFiles],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                                .frame(width: geo.size.width * CGFloat(max(0.10, store.cleanProgress)))
                                .animation(.easeInOut(duration: 0.18), value: store.cleanProgress)
                            }
                        } else {
                            LinearGradient(
                                colors: [ThemePalette.accentStart, ThemePalette.accentEnd],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            .opacity(hoverSmart ? 1.0 : 0.93)
                        }

                        HStack(spacing: 6) {
                            if store.isCleaning && store.cleaningMode != .deepPurge {
                                ProgressView()
                                    .controlSize(.small)
                                    .colorInvert()
                                    .brightness(1)
                                    .scaleEffect(0.72)
                                Text(compact ? strings.refreshing : strings.cleanStageTitle(store.cleanStage))
                                    .font(.system(size: compact ? 11 : 12, weight: .semibold))
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 11.5))
                                    .opacity(0.85)
                            } else {
                                Image(systemName: "sparkles")
                                    .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))
                                Text(strings.smartClean)
                                    .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))

                                if !compact && store.snapshot.reclaimableCacheEstimateBytes >= 256 * 1024 * 1024 {
                                    Text(strings.reclaimableHint(store.snapshot.reclaimableCacheEstimateBytes))
                                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Color.white.opacity(0.18)))
                                }
                            }
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: compact ? 32 : 35)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: ThemePalette.accentStart.opacity(hoverSmart ? 0.35 : 0.18), radius: hoverSmart ? 8 : 4, y: 2)
                }
                .buttonStyle(.plain)
                .disabled(store.isCleaning && store.cleaningMode == .deepPurge)
                .help(strings.smartCleanTooltip)
                .onHover { hoverSmart = $0 }

                // Secondary Kernel Deep Purge / Passwordless Shield button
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
                                .font(.system(size: compact ? 11 : 11.5, weight: .semibold))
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
                                .font(.system(size: compact ? 11 : 11.5, weight: .semibold))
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

            // Persistent collapsible post-clean analytics strip
            if store.isCleanSummaryVisible, let result = store.lastCleanResult {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ThemePalette.pressureColor(.normal))

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(strings.cleanReportPrimary(result))
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                            if !compact {
                                Text("· " + strings.cleanReportSecondary(
                                    result,
                                    sessionTotal: store.sessionTotalReclaimedBytes,
                                    sessionCount: store.sessionCleanCount
                                ))
                                .font(.system(size: 10, weight: .regular, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            }
                        }
                        if compact {
                            Text(strings.cleanReportSecondary(
                                result,
                                sessionTotal: store.sessionTotalReclaimedBytes,
                                sessionCount: store.sessionCleanCount
                            ))
                            .font(.system(size: 9.5, weight: .regular, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 4)

                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            store.dismissCleanSummary()
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.tertiary)
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(Color.primary.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(ThemePalette.pressureColor(.normal).opacity(colorScheme == .dark ? 0.12 : 0.08))
                        .overlay {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(ThemePalette.pressureColor(.normal).opacity(0.25), lineWidth: 0.75)
                        }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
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
