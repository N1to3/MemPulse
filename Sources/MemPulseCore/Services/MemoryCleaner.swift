import Foundation
import Darwin

public actor MemoryCleaner {
    private let telemetry: MemoryTelemetry
    private var isRunning = false

    public init(telemetry: MemoryTelemetry = MemoryTelemetry()) {
        self.telemetry = telemetry
    }

    public func runQuickRefresh(
        onProgress: @Sendable @escaping (Double) -> Void
    ) async -> MemoryCleanResult {
        guard !isRunning else {
            let snap = telemetry.readSnapshot()
            return MemoryCleanResult(
                mode: .quickRefresh,
                beforeAvailableBytes: snap.availableBytes,
                afterAvailableBytes: snap.availableBytes,
                beforeFreeBytes: snap.freeBytes,
                afterFreeBytes: snap.freeBytes,
                durationSeconds: 0,
                wasCancelled: true
            )
        }

        isRunning = true
        defer { isRunning = false }

        let startTime = Date()
        let before = telemetry.readSnapshot()
        onProgress(0.05)

        let pageSize = Int(telemetry.readPageSize())
        let chunkSize = 64 * 1024 * 1024 // 64 MB increments

        // Compute bounded, swap-safe target allocation size
        let reclaimablePool = before.cachedFilesBytes &+ before.purgeableBytes &+ before.inactiveBytes
        let maxByAvailable = UInt64(Double(before.availableBytes) * 0.70)
        let maxByTotal = UInt64(Double(before.totalBytes) * 0.45)
        let maxAbsolute: UInt64 = 6 * 1024 * 1024 * 1024 // Never exceed 6 GB temporary allocation
        let safeCap = min(maxAbsolute, min(maxByAvailable, maxByTotal))
        let targetBytes = min(safeCap, max(UInt64(chunkSize * 2), UInt64(Double(reclaimablePool) * 0.65)))
        let totalChunks = max(1, Int(targetBytes / UInt64(chunkSize)))

        let baselineSwapUsed = before.swap.usedBytes
        let minFreeFloorBytes = UInt64(Double(before.totalBytes) * 0.06)

        var mappedRegions: [UnsafeMutableRawPointer] = []
        mappedRegions.reserveCapacity(totalChunks)

        defer {
            for region in mappedRegions.reversed() {
                munmap(region, chunkSize)
            }
            mappedRegions.removeAll()
            malloc_zone_pressure_relief(nil, 0)
        }

        var cancelled = false

        for index in 0..<totalChunks {
            if Task.isCancelled {
                cancelled = true
                break
            }

            // Safety tripwires before allocating every chunk
            let current = telemetry.readSnapshot()
            if current.pressureLevel != .normal {
                break
            }
            if current.memoryStatusFreePercent < 24 {
                break
            }
            if current.freeBytes < minFreeFloorBytes && index > 1 {
                break
            }
            if current.swap.usedBytes > baselineSwapUsed &+ (64 * 1024 * 1024) {
                break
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
                break
            }

            mappedRegions.append(validPtr)

            // Touch one byte per VM page so macOS commits pages and evicts stale caches
            let bytePtr = validPtr.assumingMemoryBound(to: UInt8.self)
            let strideStep = max(4096, pageSize)
            var offset = 0
            while offset < chunkSize {
                bytePtr[offset] = UInt8((offset >> 14) & 0xFF)
                offset += strideStep
            }

            let progress = 0.1 + 0.65 * (Double(index + 1) / Double(totalChunks))
            onProgress(min(0.75, progress))

            // Brief yield so UI animates smoothly and system stays responsive
            try? await Task.sleep(nanoseconds: 18_000_000)
        }

        if !cancelled {
            onProgress(0.82)
            try? await Task.sleep(nanoseconds: 180_000_000)
        }

        // Release all mapped buffers immediately
        for region in mappedRegions.reversed() {
            munmap(region, chunkSize)
        }
        mappedRegions.removeAll()
        malloc_zone_pressure_relief(nil, 0)

        onProgress(0.92)
        try? await Task.sleep(nanoseconds: 350_000_000)

        let after = telemetry.readSnapshot()
        onProgress(1.0)

        return MemoryCleanResult(
            mode: .quickRefresh,
            beforeAvailableBytes: before.availableBytes,
            afterAvailableBytes: after.availableBytes,
            beforeFreeBytes: before.freeBytes,
            afterFreeBytes: after.freeBytes,
            durationSeconds: Date().timeIntervalSince(startTime),
            wasCancelled: cancelled
        )
    }

    public func runDeepPurge(
        authorizePasswordlessFirst: Bool = false,
        language: AppLanguage = .chinese,
        onProgress: @Sendable @escaping (Double) -> Void
    ) async -> MemoryCleanResult {
        guard !isRunning else {
            let snap = telemetry.readSnapshot()
            return MemoryCleanResult(
                mode: .deepPurge,
                beforeAvailableBytes: snap.availableBytes,
                afterAvailableBytes: snap.availableBytes,
                beforeFreeBytes: snap.freeBytes,
                afterFreeBytes: snap.freeBytes,
                durationSeconds: 0,
                wasCancelled: true
            )
        }

        isRunning = true
        defer { isRunning = false }

        let startTime = Date()
        let before = telemetry.readSnapshot()
        onProgress(0.15)

        let outcome: DeepPurgeAuthOutcome
        if authorizePasswordlessFirst {
            outcome = await DeepPurgeAuthManager.enablePasswordlessPurge(
                andRunPurgeNow: true,
                language: language
            )
        } else if await DeepPurgeAuthManager.runPasswordlessPurgeIfAvailable() {
            outcome = DeepPurgeAuthOutcome(success: true)
        } else {
            outcome = await DeepPurgeAuthManager.runOneOffPrivilegedPurge(language: language)
        }

        if outcome.cancelled {
            let nowSnap = telemetry.readSnapshot()
            onProgress(1.0)
            return MemoryCleanResult(
                mode: .deepPurge,
                beforeAvailableBytes: before.availableBytes,
                afterAvailableBytes: nowSnap.availableBytes,
                beforeFreeBytes: before.freeBytes,
                afterFreeBytes: nowSnap.freeBytes,
                durationSeconds: Date().timeIntervalSince(startTime),
                wasCancelled: true
            )
        }

        if let err = outcome.errorMessage {
            let nowSnap = telemetry.readSnapshot()
            onProgress(1.0)
            return MemoryCleanResult(
                mode: .deepPurge,
                beforeAvailableBytes: before.availableBytes,
                afterAvailableBytes: nowSnap.availableBytes,
                beforeFreeBytes: before.freeBytes,
                afterFreeBytes: nowSnap.freeBytes,
                durationSeconds: Date().timeIntervalSince(startTime),
                wasCancelled: false,
                errorMessage: err
            )
        }

        onProgress(0.85)
        try? await Task.sleep(nanoseconds: 450_000_000)
        let after = telemetry.readSnapshot()
        onProgress(1.0)

        return MemoryCleanResult(
            mode: .deepPurge,
            beforeAvailableBytes: before.availableBytes,
            afterAvailableBytes: after.availableBytes,
            beforeFreeBytes: before.freeBytes,
            afterFreeBytes: after.freeBytes,
            durationSeconds: Date().timeIntervalSince(startTime),
            wasCancelled: false
        )
    }
}
