import Foundation
import Darwin

enum MemoryPressure: Int {
    case normal = 1, warning = 2, critical = 4
}

struct SystemMemorySnapshot {
    var total: UInt64 = ProcessInfo.processInfo.physicalMemory
    var used: UInt64 = 0          // app memory + wired + compressed (Activity Monitor's "Memory Used")
    var compressed: UInt64 = 0
    var wired: UInt64 = 0         // kernel and drivers; can never be freed by closing apps
    var swapUsed: UInt64 = 0
    var swapTotal: UInt64 = 0
    var pressure: MemoryPressure = .normal

    var usedFraction: Double { total == 0 ? 0 : min(1, Double(used) / Double(total)) }
}

enum SystemMemory {
    static func snapshot() -> SystemMemorySnapshot {
        var snap = SystemMemorySnapshot()

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        if kr == KERN_SUCCESS {
            let page = UInt64(getpagesize())
            let appPages = UInt64(stats.internal_page_count) &- UInt64(stats.purgeable_count)
            let wired = UInt64(stats.wire_count)
            let compressed = UInt64(stats.compressor_page_count)
            snap.used = (appPages + wired + compressed) * page
            snap.compressed = compressed * page
            snap.wired = wired * page
        }

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0 {
            snap.swapUsed = swap.xsu_used
            snap.swapTotal = swap.xsu_total
        }

        var level: Int32 = 1
        var levelSize = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &levelSize, nil, 0) == 0 {
            snap.pressure = MemoryPressure(rawValue: Int(level)) ?? .normal
        }
        return snap
    }
}
