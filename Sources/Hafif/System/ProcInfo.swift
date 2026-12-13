import Foundation
import Darwin

/// One process at one point in time.
struct ProcSample {
    let pid: pid_t
    let ppid: pid_t
    let responsible: pid_t
    let footprint: UInt64   // bytes, same figure Activity Monitor shows as "Memory"
    let cpuNanos: UInt64    // total user+system CPU time so far
    let path: String
}

/// Thin wrappers around libproc. Everything here works without root for the user's own processes.
enum ProcInfo {
    private typealias ResponsibleFn = @convention(c) (pid_t) -> pid_t

    /// Private but stable libsystem call (used by Activity Monitor). It maps helper processes such as
    /// Safari's WebContent or Chrome's renderers to the app that is responsible for them.
    private static let responsibleFn: ResponsibleFn? = {
        let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)
        guard let sym = dlsym(rtldDefault, "responsibility_get_pid_responsible_for_pid") else { return nil }
        return unsafeBitCast(sym, to: ResponsibleFn.self)
    }()

    private static let timebase: (numer: UInt64, denom: UInt64) = {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        return (UInt64(tb.numer), UInt64(max(tb.denom, 1)))
    }()

    /// Static facts about a pid that do not change while it lives; cached to keep sampling cheap.
    private struct Static { let start: UInt64; let ppid: pid_t; let responsible: pid_t; let path: String }
    private static var cache: [pid_t: Static] = [:]

    static func allPids() -> [pid_t] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let n = pids.withUnsafeMutableBufferPointer { buf in
            proc_listallpids(buf.baseAddress, Int32(buf.count * MemoryLayout<pid_t>.size))
        }
        guard n > 0 else { return [] }
        return pids.prefix(Int(n)).filter { $0 > 0 }
    }

    static func sampleAll() -> [ProcSample] {
        let pids = allPids()
        var alive = Set<pid_t>()
        var out: [ProcSample] = []
        out.reserveCapacity(pids.count)
        for pid in pids {
            if let s = sample(pid) { out.append(s); alive.insert(pid) }
        }
        cache = cache.filter { alive.contains($0.key) }
        return out
    }

    static func sample(_ pid: pid_t) -> ProcSample? {
        var ri = rusage_info_v4()
        let rc = withUnsafeMutablePointer(to: &ri) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        guard rc == 0 else { return nil }

        let st = staticInfo(pid, start: ri.ri_proc_start_abstime)
        let cpu = (ri.ri_user_time &+ ri.ri_system_time) &* timebase.numer / timebase.denom
        return ProcSample(pid: pid, ppid: st.ppid, responsible: st.responsible,
                          footprint: ri.ri_phys_footprint, cpuNanos: cpu, path: st.path)
    }

    private static func staticInfo(_ pid: pid_t, start: UInt64) -> Static {
        if let c = cache[pid], c.start == start { return c }

        var bsd = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        let ppid: pid_t = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsd, size) == size ? pid_t(bsd.pbi_ppid) : 0

        var buf = [CChar](repeating: 0, count: 4096)
        let len = proc_pidpath(pid, &buf, UInt32(buf.count))
        let path = len > 0 ? String(cString: buf) : ""

        let resp = responsibleFn?(pid) ?? pid
        let s = Static(start: start, ppid: ppid, responsible: resp > 0 ? resp : pid, path: path)
        cache[pid] = s
        return s
    }
}
