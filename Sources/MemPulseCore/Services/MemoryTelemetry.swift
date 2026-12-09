import Foundation
import Darwin

public struct MemoryTelemetry: Sendable {
    public init() {}

    public func readSnapshot() -> MemorySnapshot {
        let totalBytes = readTotalPhysicalMemory()
        let pageSize = readPageSize()
        let vmStats = readVMStatistics64()
        let swap = readSwapUsage()
        let pressureLevel = readPressureLevel()

        let internalPages = UInt64(vmStats.internal_page_count)
        let purgeablePages = UInt64(vmStats.purgeable_count)
        let appPages = internalPages > purgeablePages ? (internalPages - purgeablePages) : 0

        let appBytes = appPages &* pageSize
        let wiredBytes = UInt64(vmStats.wire_count) &* pageSize
        let compressedBytes = UInt64(vmStats.compressor_page_count) &* pageSize
        let cachedFilesBytes = (UInt64(vmStats.external_page_count) &+ purgeablePages) &* pageSize
        let freeBytes = UInt64(vmStats.free_count) &* pageSize
        let activeBytes = UInt64(vmStats.active_count) &* pageSize
        let inactiveBytes = UInt64(vmStats.inactive_count) &* pageSize
        let purgeableBytes = purgeablePages &* pageSize
        let storedInCompressorBytes = UInt64(vmStats.total_uncompressed_pages_in_compressor) &* pageSize

        let usedBytes = min(totalBytes, appBytes &+ wiredBytes &+ compressedBytes)
        let fallbackFreePercent: Int = totalBytes > 0
            ? Int(((Double(totalBytes - usedBytes) / Double(totalBytes)) * 100.0).rounded())
            : 100
        let freePercent = readMemoryStatusFreePercent() ?? fallbackFreePercent

        return MemorySnapshot(
            timestamp: Date(),
            totalBytes: totalBytes,
            appBytes: appBytes,
            wiredBytes: wiredBytes,
            compressedBytes: compressedBytes,
            cachedFilesBytes: cachedFilesBytes,
            freeBytes: freeBytes,
            activeBytes: activeBytes,
            inactiveBytes: inactiveBytes,
            purgeableBytes: purgeableBytes,
            storedInCompressorBytes: storedInCompressorBytes,
            swap: swap,
            pressureLevel: pressureLevel,
            memoryStatusFreePercent: min(100, max(0, freePercent))
        )
    }

    public func readTotalPhysicalMemory() -> UInt64 {
        var memSize: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        let result = sysctlbyname("hw.memsize", &memSize, &size, nil, 0)
        if result == 0 && memSize > 0 {
            return memSize
        }
        return ProcessInfo.processInfo.physicalMemory
    }

    public func readPageSize() -> UInt64 {
        var pageSize: vm_size_t = 0
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        if host_page_size(host, &pageSize) == KERN_SUCCESS && pageSize > 0 {
            return UInt64(pageSize)
        }
        return UInt64(vm_kernel_page_size)
    }

    public func readVMStatistics64() -> vm_statistics64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }

        let result = withUnsafeMutablePointer(to: &stats) { statsPtr in
            statsPtr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(host, HOST_VM_INFO64, intPtr, &count)
            }
        }
        if result != KERN_SUCCESS {
            return vm_statistics64()
        }
        return stats
    }

    public func readSwapUsage() -> SwapUsageInfo {
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        let result = sysctlbyname("vm.swapusage", &swap, &size, nil, 0)
        guard result == 0 else { return .empty }
        return SwapUsageInfo(
            totalBytes: swap.xsu_total,
            usedBytes: swap.xsu_used,
            freeBytes: swap.xsu_avail,
            isEncrypted: swap.xsu_encrypted != 0
        )
    }

    public func readPressureLevel() -> MemoryPressureLevel {
        var level: Int32 = 1
        var size = MemoryLayout<Int32>.size
        let result = sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0)
        guard result == 0 else { return .normal }
        return MemoryPressureLevel(kernelLevel: level)
    }

    public func readMemoryStatusFreePercent() -> Int? {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let result = sysctlbyname("kern.memorystatus_level", &level, &size, nil, 0)
        guard result == 0 else { return nil }
        return Int(level)
    }
}
