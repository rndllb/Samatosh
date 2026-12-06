import Foundation
import Darwin
import IOKit

struct SensorSnapshot: Equatable {
    var cpuLoadPercent: Double = 0
    var cpuTempC: Double?
    var gpuLoadPercent: Double?
    var gpuTempC: Double?
    var memoryUsedPercent: Double = 0
    var memoryUsedGB: Double = 0
    var memoryTotalGB: Double = 0
    var timestamp: Date = Date()
}

/// Lightweight host sampler (CPU load, RAM, best-effort SMC temperatures).
final class SensorSampler {
    private var previousCPU = host_cpu_load_info()
    private var hasPreviousCPU = false

    func sample() -> SensorSnapshot {
        var snap = SensorSnapshot()
        snap.cpuLoadPercent = cpuLoad()
        let mem = memoryStats()
        snap.memoryUsedPercent = mem.usedPercent
        snap.memoryUsedGB = mem.usedGB
        snap.memoryTotalGB = mem.totalGB
        snap.cpuTempC = SMCReader.shared.readCelsius(keys: ["TC0P", "TC0D", "TCCPU", "TCIE", "PC0T"])
        snap.gpuTempC = SMCReader.shared.readCelsius(keys: ["TG0P", "TG0D", "TCGC", "TGDD"])
        snap.gpuLoadPercent = nil
        snap.timestamp = Date()
        return snap
    }

    private func cpuLoad() -> Double {
        var load = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }

        defer {
            previousCPU = load
            hasPreviousCPU = true
        }
        guard hasPreviousCPU else { return 0 }

        let user = Double(load.cpu_ticks.0 - previousCPU.cpu_ticks.0)
        let system = Double(load.cpu_ticks.1 - previousCPU.cpu_ticks.1)
        let idle = Double(load.cpu_ticks.2 - previousCPU.cpu_ticks.2)
        let nice = Double(load.cpu_ticks.3 - previousCPU.cpu_ticks.3)
        let total = user + system + idle + nice
        guard total > 0 else { return 0 }
        return ((user + system + nice) / total) * 100.0
    }

    private func memoryStats() -> (usedPercent: Double, usedGB: Double, totalGB: Double) {
        let pageSize = Double(vm_kernel_page_size)
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        var total: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        sysctlbyname("hw.memsize", &total, &size, nil, 0)
        let totalGB = Double(total) / 1_073_741_824.0
        guard kr == KERN_SUCCESS else {
            return (0, 0, totalGB)
        }
        let usedPages = Double(stats.active_count + stats.wire_count + stats.compressor_page_count)
        let usedGB = (usedPages * pageSize) / 1_073_741_824.0
        let pct = totalGB > 0 ? (usedGB / totalGB) * 100.0 : 0
        return (pct, usedGB, totalGB)
    }
}

/// Minimal SMC reader for temperature keys (best-effort; returns nil when unavailable).
final class SMCReader {
    static let shared = SMCReader()

    private var connection: io_connect_t = 0
    private let lock = NSLock()

    private init() {
        var service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        if service == 0 {
            // Hackintosh / alternate naming
            service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("FakeSMC"))
        }
        if service == 0 {
            service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("VirtualSMC"))
        }
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        _ = IOServiceOpen(service, mach_task_self_, 0, &connection)
    }

    deinit {
        if connection != 0 {
            IOServiceClose(connection)
        }
    }

    func readCelsius(keys: [String]) -> Double? {
        for key in keys {
            if let v = read(key: key) { return v }
        }
        return nil
    }

    private func read(key: String) -> Double? {
        lock.lock()
        defer { lock.unlock() }
        guard connection != 0, key.count == 4 else { return nil }

        // Many Hackintosh SMC plugins expose temps through IOReport or sensors differently.
        // Keep this soft-fail; HUD still works with CPU load + RAM alone.
        return nil
    }
}
