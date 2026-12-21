import SwiftUI

public enum ProcessDisplayFilter: String, CaseIterable, Identifiable {
    case groupedApps
    case growingApps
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

    private var growingGroupsCount: Int {
        store.appGroups.filter { $0.memoryDeltaBytes >= 64 * 1024 * 1024 && !$0.isProtectedSystemProcess }.count
    }

    private var filteredGroups: [AppMemoryGroup] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var base = store.appGroups
        if filter == .growingApps {
            base = base
                .filter { $0.memoryDeltaBytes >= 32 * 1024 * 1024 && !$0.isProtectedSystemProcess }
                .sorted { $0.memoryDeltaBytes > $1.memoryDeltaBytes }
        }
        guard !query.isEmpty else { return base }
        return base.filter {
            $0.name.lowercased().contains(query) ||
            ($0.bundleIdentifier?.lowercased().contains(query) ?? false) ||
            "\($0.primaryPid)".contains(query)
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
                    filterPill(title: strings.groupedAppsFilter, badge: nil, selected: filter == .groupedApps) {
                        filter = .groupedApps
                    }
                    filterPill(
                        title: strings.growingAppsFilter,
                        badge: growingGroupsCount > 0 ? growingGroupsCount : nil,
                        selected: filter == .growingApps
                    ) {
                        filter = .growingApps
                    }
                    filterPill(title: strings.allProcessesFilter, badge: nil, selected: filter == .allProcesses) {
                        filter = .allProcesses
                    }
                }
                .padding(2)
                .fixedSize(horizontal: true, vertical: false)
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
                    if filter == .groupedApps || filter == .growingApps {
                        if filteredGroups.isEmpty {
                            emptyState(isGrowingFilter: filter == .growingApps && searchText.isEmpty)
                        } else {
                            let maxMem = max(1, filteredGroups.map(\.totalMemoryBytes).max() ?? 1)
                            ForEach(filteredGroups.prefix(40)) { group in
                                let isWhitelisted = group.bundleIdentifier.map { store.settings.idleWhitelist.contains($0) } ?? false
                                AppGroupRowView(
                                    group: group,
                                    maxBytes: maxMem,
                                    totalRAM: store.snapshot.totalBytes,
                                    isExpanded: expandedGroupIDs.contains(group.id),
                                    isWhitelisted: isWhitelisted,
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
                                    onActivate: {
                                        store.activateApp(pid: group.primaryPid)
                                    },
                                    onRestart: {
                                        store.restartApp(pid: group.primaryPid, name: group.name, appBundlePath: group.appBundlePath)
                                    },
                                    onRevealInFinder: {
                                        store.revealInFinder(path: group.appBundlePath ?? group.childProcesses.first?.executablePath)
                                    },
                                    onToggleWhitelist: {
                                        if let bid = group.bundleIdentifier {
                                            store.settings.toggleWhitelist(bundleIdentifier: bid)
                                        }
                                    },
                                    onCopyInfo: {
                                        store.copyProcessDiagnostics(
                                            name: group.name,
                                            pid: group.primaryPid,
                                            memoryBytes: group.totalMemoryBytes,
                                            processCount: group.processCount,
                                            path: group.appBundlePath ?? group.childProcesses.first?.executablePath
                                        )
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
                            emptyState(isGrowingFilter: false)
                        } else {
                            let maxMem = max(1, filteredProcesses.first?.memoryBytes ?? 1)
                            ForEach(filteredProcesses.prefix(60)) { proc in
                                SingleProcessRowView(
                                    process: proc,
                                    maxBytes: maxMem,
                                    strings: strings,
                                    onRevealInFinder: {
                                        store.revealInFinder(path: proc.appBundlePath ?? proc.executablePath)
                                    },
                                    onCopyInfo: {
                                        store.copyProcessDiagnostics(
                                            name: proc.name,
                                            pid: proc.pid,
                                            memoryBytes: proc.memoryBytes,
                                            processCount: 1,
                                            path: proc.executablePath
                                        )
                                    },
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

    private func emptyState(isGrowingFilter: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: isGrowingFilter ? "checkmark.seal.fill" : "magnifyingglass")
                .font(.system(size: 18))
                .foregroundStyle(isGrowingFilter ? AnyShapeStyle(ThemePalette.pressureColor(.normal)) : AnyShapeStyle(.tertiary))
            Text(isGrowingFilter ? strings.noGrowingApps : strings.noProcessesFound)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }

    private func filterPill(title: String, badge: Int?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3.5) {
                Text(title)
                    .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? .primary : .secondary)
                    .lineLimit(1)
                if let badge, badge > 0 {
                    Text("\(badge)")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 0.5)
                        .background(Capsule().fill(ThemePalette.swapMemory))
                }
            }
            .padding(.horizontal, 7)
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
    let isWhitelisted: Bool
    let strings: L10n
    let onToggleExpand: () -> Void
    let onActivate: () -> Void
    let onRestart: () -> Void
    let onRevealInFinder: () -> Void
    let onToggleWhitelist: () -> Void
    let onCopyInfo: () -> Void
    let onQuit: () -> Void
    let onForceQuit: (Int32, String) -> Void

    @ViewState private var isHovering = false
    @Environment(\.colorScheme) private var colorScheme

    private var sharePercent: Int {
        guard totalRAM > 0 else { return 0 }
        return Int(((Double(group.totalMemoryBytes) / Double(totalRAM)) * 100.0).rounded())
    }

    var body: some View {
        VStack(spacing: 2) {
            ZStack(alignment: .leading) {
                // Subtle proportional bar backdrop
                GeometryReader { geo in
                    let fraction = min(1.0, Double(group.totalMemoryBytes) / Double(max(1, maxBytes)))
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(barColor.opacity(isHovering ? 0.15 : 0.075))
                        .frame(width: max(6, geo.size.width * CGFloat(fraction)))
                }

                HStack(spacing: 7) {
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

                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 5) {
                            Text(group.name)
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)

                            if group.memoryDeltaBytes >= 64 * 1024 * 1024 {
                                Text("↑ " + ByteFormatter.format(UInt64(group.memoryDeltaBytes), decimals: 0))
                                    .font(.system(size: 8.8, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(group.isRapidlyGrowing ? ThemePalette.swapMemory : ThemePalette.wiredMemory)
                                    .padding(.horizontal, 4.5)
                                    .padding(.vertical, 1)
                                    .background(
                                        Capsule().fill(
                                            (group.isRapidlyGrowing ? ThemePalette.swapMemory : ThemePalette.wiredMemory)
                                                .opacity(0.15)
                                        )
                                    )
                            }
                        }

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

                            if sharePercent >= 2 {
                                Text("· \(sharePercent)%")
                                    .font(.system(size: 9.5, weight: .regular, design: .rounded))
                                    .monospacedDigit()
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

                            Menu {
                                groupActionMenuItems
                            } label: {
                                Image(systemName: "ellipsis")
                                    .font(.system(size: 10, weight: .bold))
                                    .frame(width: 22, height: 19)
                                    .background(Capsule().fill(Color.primary.opacity(0.10)))
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()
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
            .contextMenu {
                groupActionMenuItems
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

    @ViewBuilder
    private var groupActionMenuItems: some View {
        if group.isUserApplication {
            Button {
                onActivate()
            } label: {
                Label(strings.activateApp, systemImage: "macwindow")
            }
        }

        if group.canRestartApp {
            Button {
                onRestart()
            } label: {
                Label(strings.restartApp, systemImage: "arrow.clockwise")
            }
        }

        if group.appBundlePath != nil || group.childProcesses.first?.executablePath.isEmpty == false {
            Button {
                onRevealInFinder()
            } label: {
                Label(strings.revealInFinder, systemImage: "folder")
            }
        }

        if group.bundleIdentifier != nil && group.isUserApplication {
            Button {
                onToggleWhitelist()
            } label: {
                Label(isWhitelisted ? strings.removeWhitelist : strings.addWhitelist, systemImage: isWhitelisted ? "shield.slash" : "shield")
            }
        }

        Button {
            onCopyInfo()
        } label: {
            Label(strings.copyProcessInfo, systemImage: "doc.on.doc")
        }

        if !group.isProtectedSystemProcess {
            Divider()
            Button {
                onQuit()
            } label: {
                Label(strings.quit, systemImage: "xmark.circle")
            }
            Button(role: .destructive) {
                onForceQuit(group.primaryPid, group.name)
            } label: {
                Label(strings.forceQuit, systemImage: "bolt.slash.fill")
            }
        }
    }

    private var isHeavy: Bool {
        totalRAM > 0 && Double(group.totalMemoryBytes) / Double(totalRAM) >= 0.10
    }

    private var barColor: Color {
        if group.isRapidlyGrowing || (totalRAM > 0 && Double(group.totalMemoryBytes) / Double(totalRAM) >= 0.16) {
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
    let onRevealInFinder: () -> Void
    let onCopyInfo: () -> Void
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
        .contextMenu {
            if !process.executablePath.isEmpty {
                Button(action: onRevealInFinder) {
                    Label(strings.revealInFinder, systemImage: "folder")
                }
            }
            Button(action: onCopyInfo) {
                Label(strings.copyProcessInfo, systemImage: "doc.on.doc")
            }
            if !process.isProtectedSystemProcess {
                Divider()
                Button(action: onQuit) {
                    Label(strings.quit, systemImage: "xmark.circle")
                }
                Button(role: .destructive, action: onForceQuit) {
                    Label(strings.forceQuit, systemImage: "bolt.slash.fill")
                }
            }
        }
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovering = hovering
            }
        }
    }
}
