import Foundation
import Darwin

public actor MemoryCleaner {
    private let telemetry: MemoryTelemetry
    private var isRunning = false

    public init(telemetry: MemoryTelemetry = MemoryTelemetry()) {
        self.telemetry = telemetry
    }

    /// Adaptive Smart Clean:
    /// - Uses zero-allocation kernel `/usr/sbin/purge` immediately when passwordless Deep Purge is already authorized;
    /// - Otherwise runs plateau-aware, strict 16 MB Swap-guarded userspace cache eviction + heap pressure relief.
    public func runSmartClean(
        preferPasswordlessPurge: Bool,
        quitIdleCount: Int = 0,
        baselineBefore: MemorySnapshot? = nil,
        onStage: @Sendable @escaping (MemoryCleanStage) -> Void = { _ in },
        onProgress: @Sendable @escaping (Double) -> Void
    ) async -> MemoryCleanResult {
        if preferPasswordlessPurge {
            let result = await runDeepPurge(
                modeOverride: .smartClean,
                authorizePasswordlessFirst: false,
                allowInteractiveFallback: false,
                baselineBefore: baselineBefore,
                quitIdleCount: quitIdleCount,
                onStage: onStage,
                onProgress: onProgress
            )
            // If sudoers rule worked cleanly, return immediately; otherwise gracefully fall back to userspace refresh
            if result.errorMessage == nil && !result.wasCancelled {
                return result
            }
        }

        return await runQuickRefresh(
            modeOverride: .smartClean,
            baselineBefore: baselineBefore,
            quitIdleCount: quitIdleCount,
            onStage: onStage,
            onProgress: onProgress
        )
    }

    public func runQuickRefresh(
        modeOverride: MemoryCleanMode = .quickRefresh,
        baselineBefore: MemorySnapshot? = nil,
        quitIdleCount: Int = 0,
        onStage: @Sendable @escaping (MemoryCleanStage) -> Void = { _ in },
        onProgress: @Sendable @escaping (Double) -> Void
    ) async -> MemoryCleanResult {
        guard !isRunning else {
            let snap = telemetry.readSnapshot()
            return Self.makeResult(
                mode: modeOverride,
                before: snap,
                after: snap,
                duration: 0,
                quitIdleCount: quitIdleCount,
                stopReason: .cancelled,
                wasCancelled: true
            )
        }

        isRunning = true
        defer { isRunning = false }

        let startTime = Date()
        onStage(.preparing)
        let before = baselineBefore ?? telemetry.readSnapshot()
        onProgress(0.06)

        // Stage 1: Release process malloc heap zones first
        onStage(.reclaimingHeap)
        malloc_zone_pressure_relief(nil, 0)
        onProgress(0.12)

        let pageSize = Int(telemetry.readPageSize())
        let chunkSize = 32 * 1024 * 1024 // 32 MB fine-grained increments for fast plateau & tripwire response

        // Target free + 82% of reclaimable file cache so XNU actually evicts stale external/purgeable pages
        // without exceeding safe physical bounds.
        let currentSnap = telemetry.readSnapshot()
        let desiredEviction = currentSnap.freeBytes &+ UInt64(Double(currentSnap.cachedFilesBytes) * 0.82)
        let maxByTotal = UInt64(Double(before.totalBytes) * 0.52)
        let maxAbsolute: UInt64 = 8 * 1024 * 1024 * 1024 // Cap at 8 GB
        let safeCap = min(maxAbsolute, maxByTotal)
        let targetBytes = min(safeCap, max(UInt64(chunkSize * 2), desiredEviction))
        let totalChunks = max(1, Int(targetBytes / UInt64(chunkSize)))

        let baselineSwapUsed = currentSnap.swap.usedBytes
        let minFreeFloorBytes = UInt64(Double(before.totalBytes) * 0.045)

        var mappedRegions: [UnsafeMutableRawPointer] = []
        mappedRegions.reserveCapacity(totalChunks)

        defer {
            for region in mappedRegions.reversed() {
                munmap(region, chunkSize)
            }
            mappedRegions.removeAll()
            malloc_zone_pressure_relief(nil, 0)
        }

        onStage(.evictingCache)
        var cancelled = false
        var stopReason: MemoryCleanStopReason = .completed
        var lastCachedBytes = currentSnap.cachedFilesBytes
        var plateauStreak = 0

        for index in 0..<totalChunks {
            if Task.isCancelled {
                cancelled = true
                stopReason = .cancelled
                break
            }

            let live = telemetry.readSnapshot()

            // Strict 4-layer safety tripwires: never push system into warning pressure or SSD swap thrashing
            if live.pressureLevel != .normal || live.memoryStatusFreePercent < 22 {
                stopReason = .safetyGuardProtected
                break
            }
            if live.freeBytes < minFreeFloorBytes && index > 2 {
                stopReason = .safetyGuardProtected
                break
            }
            // Tight 16 MB Swap guard (4x stricter than v1.0)
            if live.swap.usedBytes > baselineSwapUsed &+ (16 * 1024 * 1024) {
                stopReason = .safetyGuardProtected
                break
            }

            // Plateau detection: once file cache drops below 220 MB or stops shrinking across 4 chunks, finish early!
            if index >= 3 {
                if live.cachedFilesBytes < 220 * 1024 * 1024 {
                    stopReason = .cachePlateauReached
                    break
                }
                let cacheDrop = lastCachedBytes > live.cachedFilesBytes ? (lastCachedBytes - live.cachedFilesBytes) : 0
                if cacheDrop < 6 * 1024 * 1024 {
                    plateauStreak += 1
                    if plateauStreak >= 4 {
                        stopReason = .cachePlateauReached
                        break
                    }
                } else {
                    plateauStreak = 0
                    lastCachedBytes = live.cachedFilesBytes
                }
            }

            let rawPtr = mmap(
                nil,
                chunkSize,
                PROT_READ | PROT_WRITE,
                MAP_PRIVATE | MAP_ANON,
                -1,
                0
            )
            guard rawPtr != MAP_FAILED, let validPtr = rawPtr else {
                stopReason = .safetyGuardProtected
                break
            }

            mappedRegions.append(validPtr)

            // Commit one byte per VM page so XNU backs pages and reclaims stale cache
            let bytePtr = validPtr.assumingMemoryBound(to: UInt8.self)
            let strideStep = max(4096, pageSize)
            var offset = 0
            while offset < chunkSize {
                bytePtr[offset] = UInt8((offset >> 14) & 0xFF)
                offset += strideStep
            }

            let progress = 0.14 + 0.66 * (Double(index + 1) / Double(totalChunks))
            onProgress(min(0.80, progress))

            try? await Task.sleep(nanoseconds: 12_000_000)
        }

        onStage(.verifying)
        if !cancelled {
            onProgress(0.86)
            try? await Task.sleep(nanoseconds: 110_000_000)
        }

        // Release all mapped buffers immediately in reverse order
        for region in mappedRegions.reversed() {
            munmap(region, chunkSize)
        }
        mappedRegions.removeAll()
        malloc_zone_pressure_relief(nil, 0)

        onProgress(0.94)
        try? await Task.sleep(nanoseconds: 280_000_000)

        let after = telemetry.readSnapshot()
        onProgress(1.0)

        return Self.makeResult(
            mode: modeOverride,
            before: before,
            after: after,
            duration: Date().timeIntervalSince(startTime),
            quitIdleCount: quitIdleCount,
            stopReason: stopReason,
            wasCancelled: cancelled
        )
    }

    public func runDeepPurge(
        modeOverride: MemoryCleanMode = .deepPurge,
        authorizePasswordlessFirst: Bool = false,
        allowInteractiveFallback: Bool = true,
        language: AppLanguage = .chinese,
        baselineBefore: MemorySnapshot? = nil,
        quitIdleCount: Int = 0,
        onStage: @Sendable @escaping (MemoryCleanStage) -> Void = { _ in },
        onProgress: @Sendable @escaping (Double) -> Void
    ) async -> MemoryCleanResult {
        guard !isRunning else {
            let snap = telemetry.readSnapshot()
            return Self.makeResult(
                mode: modeOverride,
                before: snap,
                after: snap,
                duration: 0,
                quitIdleCount: quitIdleCount,
                stopReason: .cancelled,
                wasCancelled: true
            )
        }

        isRunning = true
        defer { isRunning = false }

        let startTime = Date()
        onStage(.preparing)
        let before = baselineBefore ?? telemetry.readSnapshot()
        onProgress(0.12)

        onStage(.reclaimingHeap)
        malloc_zone_pressure_relief(nil, 0)
        onProgress(0.22)

        onStage(.purgingKernel)
        let outcome: DeepPurgeAuthOutcome
        if authorizePasswordlessFirst {
            outcome = await DeepPurgeAuthManager.enablePasswordlessPurge(
                andRunPurgeNow: true,
                language: language
            )
        } else if await DeepPurgeAuthManager.runPasswordlessPurgeIfAvailable() {
            outcome = DeepPurgeAuthOutcome(success: true)
        } else if allowInteractiveFallback {
            outcome = await DeepPurgeAuthManager.runOneOffPrivilegedPurge(language: language)
        } else {
            outcome = DeepPurgeAuthOutcome(success: false, errorMessage: "Passwordless purge unavailable")
        }

        if outcome.cancelled {
            let nowSnap = telemetry.readSnapshot()
            onProgress(1.0)
            return Self.makeResult(
                mode: modeOverride,
                before: before,
                after: nowSnap,
                duration: Date().timeIntervalSince(startTime),
                quitIdleCount: quitIdleCount,
                stopReason: .cancelled,
                wasCancelled: true
            )
        }

        if let err = outcome.errorMessage {
            let nowSnap = telemetry.readSnapshot()
            onProgress(1.0)
            return Self.makeResult(
                mode: modeOverride,
                before: before,
                after: nowSnap,
                duration: Date().timeIntervalSince(startTime),
                quitIdleCount: quitIdleCount,
                stopReason: .completed,
                wasCancelled: false,
                errorMessage: err
            )
        }

        onStage(.verifying)
        onProgress(0.86)
        malloc_zone_pressure_relief(nil, 0)
        try? await Task.sleep(nanoseconds: 360_000_000)
        let after = telemetry.readSnapshot()
        onProgress(1.0)

        return Self.makeResult(
            mode: modeOverride,
            before: before,
            after: after,
            duration: Date().timeIntervalSince(startTime),
            quitIdleCount: quitIdleCount,
            stopReason: .completed,
            wasCancelled: false
        )
    }

    private static func makeResult(
        mode: MemoryCleanMode,
        before: MemorySnapshot,
        after: MemorySnapshot,
        duration: TimeInterval,
        quitIdleCount: Int,
        stopReason: MemoryCleanStopReason,
        wasCancelled: Bool,
        errorMessage: String? = nil
    ) -> MemoryCleanResult {
        MemoryCleanResult(
            mode: mode,
            beforeAvailableBytes: before.availableBytes,
            afterAvailableBytes: after.availableBytes,
            beforeFreeBytes: before.freeBytes,
            afterFreeBytes: after.freeBytes,
            beforeCachedBytes: before.cachedFilesBytes,
            afterCachedBytes: after.cachedFilesBytes,
            beforeCompressedBytes: before.compressedBytes,
            afterCompressedBytes: after.compressedBytes,
            beforePressurePercent: before.pressurePercent,
            afterPressurePercent: after.pressurePercent,
            quitIdleAppCount: quitIdleCount,
            stopReason: stopReason,
            durationSeconds: duration,
            wasCancelled: wasCancelled,
            errorMessage: errorMessage
        )
    }
}
