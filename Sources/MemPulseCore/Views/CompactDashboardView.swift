import SwiftUI

public struct CompactDashboardView: View {
    @ObservedObject var store: MemoryStore

    public init(store: MemoryStore) {
        self.store = store
    }

    private var strings: L10n { L10n(store.settings.language) }

    public var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                MemoryRingGaugeView(
                    snapshot: store.snapshot,
                    isCleaning: store.isCleaning,
                    cleanProgress: store.cleanProgress,
                    displayMetric: store.settings.gaugeMetric,
                    language: store.settings.language,
                    size: 98,
                    onToggleMetric: {
                        store.settings.gaugeMetric = store.settings.gaugeMetric == .available ? .usedPercent : .available
                    }
                )

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(ThemePalette.pressureColor(store.snapshot.pressureLevel))
                            .frame(width: 7, height: 7)
                        Text(strings.pressureTitle(store.snapshot.pressureLevel))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(ThemePalette.pressureColor(store.snapshot.pressureLevel))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(ThemePalette.pressureColor(store.snapshot.pressureLevel).opacity(0.14)))

                    compactStatRow(label: strings.usedLabel, value: ByteFormatter.format(store.snapshot.usedBytes, decimals: 2))
                    compactStatRow(label: strings.cachedFiles, value: ByteFormatter.format(store.snapshot.cachedFilesBytes, decimals: 2))
                    compactStatRow(label: strings.swapUsed, value: ByteFormatter.format(store.snapshot.swap.usedBytes, decimals: 1))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .glassCard(cornerRadius: 13, padding: 12)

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
