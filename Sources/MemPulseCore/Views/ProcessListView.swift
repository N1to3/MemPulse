import SwiftUI

public enum ProcessDisplayFilter: String, CaseIterable, Identifiable {
    case groupedApps
    case allProcesses

    public var id: String { rawValue }
}

public struct ProcessListView: View {
    @ObservedObject var store: MemoryStore
    @ViewState private var filter: ProcessDisplayFilter = .groupedApps
    @ViewState private var searchText: String = ""
    @ViewState private var expandedGroupIDs: Set<String> = []
    @ViewState private var forceQuitTarget: (pid: Int32, name: String)?

    @Environment(\.colorScheme) private var colorScheme

    public init(store: MemoryStore) {
        self.store = store
    }

    private var strings: L10n { L10n(store.settings.language) }

    private var filteredGroups: [AppMemoryGroup] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return store.appGroups }
        return store.appGroups.filter {
            $0.name.lowercased().contains(query) ||
            ($0.bundleIdentifier?.lowercased().contains(query) ?? false)
        }
    }

    private var filteredProcesses: [ProcessMemoryItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return store.processes }
        return store.processes.filter {
            $0.name.lowercased().contains(query) ||
            "\($0.pid)".contains(query)
        }
    }

    public var body: some View {
        VStack(spacing: 8) {
            // Filter bar + inline search
            HStack(spacing: 6) {
                HStack(spacing: 2) {
                    filterPill(title: strings.groupedAppsFilter, selected: filter == .groupedApps) {
                        filter = .groupedApps
                    }
                    filterPill(title: strings.allProcessesFilter, selected: filter == .allProcesses) {
                        filter = .allProcesses
                    }
                }
                .padding(2)
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.045))
                }

                HStack(spacing: 4) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                    TextField(strings.searchPlaceholder, text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(colorScheme == .dark ? Color.white.opacity(0.055) : Color.black.opacity(0.04))
                }
            }

            // Scrollable list
            ScrollView {
                LazyVStack(spacing: 3) {
                    if filter == .groupedApps {
                        if filteredGroups.isEmpty {
                            emptyState
                        } else {
                            let maxMem = max(1, filteredGroups.first?.totalMemoryBytes ?? 1)
                            ForEach(filteredGroups.prefix(40)) { group in
                                AppGroupRowView(
                                    group: group,
                                    maxBytes: maxMem,
                                    totalRAM: store.snapshot.totalBytes,
                                    isExpanded: expandedGroupIDs.contains(group.id),
                                    strings: strings,
                                    onToggleExpand: {
                                        withAnimation(.easeInOut(duration: 0.18)) {
                                            if expandedGroupIDs.contains(group.id) {
                                                expandedGroupIDs.remove(group.id)
                                            } else {
                                                expandedGroupIDs.insert(group.id)
                                            }
                                        }
                                    },
                                    onQuit: {
                                        store.quitApp(pid: group.primaryPid)
                                    },
                                    onForceQuit: { pid, name in
                                        forceQuitTarget = (pid, name)
                                    }
                                )
                            }
                        }
                    } else {
                        if filteredProcesses.isEmpty {
                            emptyState
                        } else {
                            let maxMem = max(1, filteredProcesses.first?.memoryBytes ?? 1)
                            ForEach(filteredProcesses.prefix(60)) { proc in
                                SingleProcessRowView(
                                    process: proc,
                                    maxBytes: maxMem,
                                    strings: strings,
                                    onQuit: {
                                        store.quitApp(pid: proc.pid)
                                    },
                                    onForceQuit: {
                                        forceQuitTarget = (proc.pid, proc.name)
                                    }
                                )
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.automatic)
        }
        .alert(
            strings.forceQuitTitle,
            isPresented: Binding(
                get: { forceQuitTarget != nil },
                set: { if !$0 { forceQuitTarget = nil } }
            ),
            presenting: forceQuitTarget
        ) { target in
            Button(strings.cancel, role: .cancel) {}
            Button(strings.forceQuit, role: .destructive) {
                store.forceQuitProcess(pid: target.pid)
            }
        } message: { target in
            Text(strings.forceQuitMessage(target.name))
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18))
                .foregroundStyle(.tertiary)
            Text(strings.noProcessesFound)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }

    private func filterPill(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? .primary : .secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(colorScheme == .dark ? Color.white.opacity(0.14) : Color.white)
                            .shadow(color: Color.black.opacity(0.08), radius: 2, y: 1)
                    }
                }
        }
        .buttonStyle(.plain)
    }
}

private struct AppGroupRowView: View {
    let group: AppMemoryGroup
    let maxBytes: UInt64
    let totalRAM: UInt64
    let isExpanded: Bool
    let strings: L10n
    let onToggleExpand: () -> Void
    let onQuit: () -> Void
    let onForceQuit: (Int32, String) -> Void

    @ViewState private var isHovering = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 2) {
            ZStack(alignment: .leading) {
                // Subtle proportional bar backdrop
                GeometryReader { geo in
                    let fraction = min(1.0, Double(group.totalMemoryBytes) / Double(max(1, maxBytes)))
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(barColor.opacity(isHovering ? 0.14 : 0.075))
                        .frame(width: max(6, geo.size.width * CGFloat(fraction)))
                }

                HStack(spacing: 8) {
                    // Expand chevron for multi-process groups
                    if group.processCount > 1 {
                        Button(action: onToggleExpand) {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.tertiary)
                                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                                .frame(width: 12, height: 20)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Spacer().frame(width: 12)
                    }

                    Image(nsImage: AppIconCache.shared.icon(forAppBundlePath: group.appBundlePath))
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 20, height: 20)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(group.name)
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)

                        HStack(spacing: 5) {
                            if group.processCount > 1 {
                                Text(strings.processCountBadge(group.processCount))
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("PID \(group.primaryPid)")
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    if isHovering && !group.isProtectedSystemProcess {
                        HStack(spacing: 4) {
                            Button(action: onQuit) {
                                Text(strings.quit)
                                    .font(.system(size: 10, weight: .semibold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(Color.primary.opacity(0.11)))
                            }
                            .buttonStyle(.plain)

                            Button {
                                onForceQuit(group.primaryPid, group.name)
                            } label: {
                                Text(strings.forceQuit)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(ThemePalette.swapMemory.opacity(0.9)))
                            }
                            .buttonStyle(.plain)
                        }
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                    } else {
                        Text(ByteFormatter.format(group.totalMemoryBytes, decimals: 1))
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(isHeavy ? barColor : .primary)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5.5)
            }
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isHovering ? (colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.04)) : Color.clear)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if group.processCount > 1 {
                    onToggleExpand()
                }
            }
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.12)) {
                    isHovering = hovering
                }
            }

            // Expanded child helper rows
            if isExpanded && group.processCount > 1 {
                VStack(spacing: 2) {
                    ForEach(group.childProcesses.prefix(12)) { child in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color.secondary.opacity(0.35))
                                .frame(width: 4, height: 4)
                            Text(child.name)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Text("#\(child.pid)")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(.tertiary)
                            Spacer()
                            Text(ByteFormatter.format(child.memoryBytes, decimals: 1))
                                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                            if !child.isProtectedSystemProcess {
                                Button {
                                    onForceQuit(child.pid, child.name)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary.opacity(0.7))
                                }
                                .buttonStyle(.plain)
                                .help(strings.forceQuit)
                            }
                        }
                        .padding(.leading, 32)
                        .padding(.trailing, 8)
                        .padding(.vertical, 2.5)
                    }
                }
                .padding(.bottom, 4)
            }
        }
    }

    private var isHeavy: Bool {
        totalRAM > 0 && Double(group.totalMemoryBytes) / Double(totalRAM) >= 0.10
    }

    private var barColor: Color {
        if totalRAM > 0 && Double(group.totalMemoryBytes) / Double(totalRAM) >= 0.16 {
            return ThemePalette.swapMemory
        } else if totalRAM > 0 && Double(group.totalMemoryBytes) / Double(totalRAM) >= 0.08 {
            return ThemePalette.wiredMemory
        }
        return ThemePalette.appMemory
    }
}

private struct SingleProcessRowView: View {
    let process: ProcessMemoryItem
    let maxBytes: UInt64
    let strings: L10n
    let onQuit: () -> Void
    let onForceQuit: () -> Void

    @ViewState private var isHovering = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack(alignment: .leading) {
            GeometryReader { geo in
                let fraction = min(1.0, Double(process.memoryBytes) / Double(max(1, maxBytes)))
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(ThemePalette.appMemory.opacity(isHovering ? 0.14 : 0.065))
                    .frame(width: max(4, geo.size.width * CGFloat(fraction)))
            }

            HStack(spacing: 8) {
                Image(nsImage: AppIconCache.shared.icon(forAppBundlePath: process.appBundlePath))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 18, height: 18)

                VStack(alignment: .leading, spacing: 1) {
                    Text(process.name)
                        .font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1)
                    Text("PID \(process.pid)")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }

                Spacer(minLength: 4)

                if isHovering && !process.isProtectedSystemProcess {
                    HStack(spacing: 4) {
                        Button(action: onQuit) {
                            Text(strings.quit)
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.primary.opacity(0.11)))
                        }
                        .buttonStyle(.plain)

                        Button(action: onForceQuit) {
                            Text(strings.forceQuit)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(ThemePalette.swapMemory.opacity(0.9)))
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    Text(ByteFormatter.format(process.memoryBytes, decimals: 1))
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
        }
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovering ? (colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.04)) : Color.clear)
        }
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovering = hovering
            }
        }
    }
}
