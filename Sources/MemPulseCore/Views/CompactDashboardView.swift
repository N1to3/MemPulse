import SwiftUI

public struct CompactDashboardView: View {
    @ObservedObject var store: MemoryStore

    public init(store: MemoryStore) {
        self.store = store
    }

    private var strings: L10n { L10n(store.settings.language) }

    public var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                MemoryRingGaugeView(
                    snapshot: store.snapshot,
                    isCleaning: store.isCleaning,
                    cleanStage: store.cleanStage,
                    cleanProgress: store.cleanProgress,
                    displayMetric: store.settings.gaugeMetric,
                    language: store.settings.language,
                    size: 96,
                    onToggleMetric: {
                        store.settings.gaugeMetric = store.settings.gaugeMetric.next
                    }
                )

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(ThemePalette.pressureColor(store.snapshot.pressureLevel))
                            .frame(width: 6.5, height: 6.5)
                        Text(strings.pressureTitle(store.snapshot.pressureLevel))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(ThemePalette.pressureColor(store.snapshot.pressureLevel))
                        Spacer()
                        Text("\(store.snapshot.pressurePercent)%")
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(ThemePalette.pressureColor(store.snapshot.pressureLevel).opacity(0.13)))

                    compactStatRow(label: strings.usedLabel, value: ByteFormatter.format(store.snapshot.usedBytes, decimals: 2))
                    compactStatRow(label: strings.cachedFiles, value: ByteFormatter.format(store.snapshot.cachedFilesBytes, decimals: 2))
                    compactStatRow(label: strings.swapUsed, value: ByteFormatter.format(store.snapshot.swap.usedBytes, decimals: 1))

                    if let topHog = store.appGroups.first {
                        HStack(spacing: 4) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(ThemePalette.wiredMemory)
                            Text(topHog.name)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(ByteFormatter.format(topHog.totalMemoryBytes, decimals: 1))
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .padding(.top, 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .glassCard(cornerRadius: 13, padding: 11)

            MemoryBreakdownView(
                snapshot: store.snapshot,
                language: store.settings.language,
                compact: true
            )
            .glassCard(cornerRadius: 12, padding: 10)

            ActionBarView(store: store, compact: true)
        }
    }

    private func compactStatRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
    }
}
