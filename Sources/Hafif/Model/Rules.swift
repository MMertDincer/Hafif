import Foundation

// Pure decision logic, kept free of AppKit and global state so it can be unit tested.

enum Grouping {
    /// Finds which app (by its main pid) a process belongs to:
    /// the app itself → its "responsible" app → an app among its ancestors → an app whose bundle contains it.
    static func owner(pid: pid_t, responsible: pid_t, ppid: pid_t, path: String,
                      appPids: Set<pid_t>, parent: [pid_t: pid_t], bundlePaths: [(prefix: String, pid: pid_t)]) -> pid_t? {
        if appPids.contains(pid) { return pid }
        if appPids.contains(responsible) { return responsible }
        var cur = ppid, hops = 0
        while cur > 1 && hops < 12 {
            if appPids.contains(cur) { return cur }
            cur = parent[cur] ?? 0
            hops += 1
        }
        for b in bundlePaths where path.hasPrefix(b.prefix) { return b.pid }
        return nil
    }
}

extension Grouping {
    /// Display name for a background process: the enclosing app's name when it lives inside an .app
    /// bundle ("/Applications/Cursor.app/…/Cursor Helper" → "Cursor"), otherwise the executable name.
    static func backgroundName(path: String) -> String {
        if let r = path.range(of: ".app/") {
            let appPath = path[..<r.lowerBound]
            if let slash = appPath.lastIndex(of: "/") { return String(appPath[appPath.index(after: slash)...]) }
            return String(appPath)
        }
        let name = (path as NSString).lastPathComponent
        return name.isEmpty ? "?" : name
    }
}

enum LeakDetector {
    static let minPoints = 30
    static let minMinutes = 20.0
    static let minGrowth: UInt64 = 500 * 1_048_576
    static let minR2 = 0.9

    struct Finding: Equatable { let minutes: Int; let grew: UInt64 }

    /// A leak is steady, almost straight-line growth (R² ≥ 0.9) of 500 MB+ over 20+ minutes.
    /// `points` are (seconds since some origin, bytes), oldest first.
    static func analyze(_ points: [(t: TimeInterval, bytes: UInt64)], now: TimeInterval) -> Finding? {
        guard points.count >= minPoints, let first = points.first, let last = points.last else { return nil }
        let minutes = (now - first.t) / 60
        guard minutes >= minMinutes, last.bytes > first.bytes, last.bytes - first.bytes >= minGrowth else { return nil }

        let n = Double(points.count)
        let xs = points.map { $0.t - first.t }
        let ys = points.map { Double($0.bytes) }
        let mx = xs.reduce(0, +) / n, my = ys.reduce(0, +) / n
        var sxy = 0.0, sxx = 0.0, syy = 0.0
        for i in points.indices {
            sxy += (xs[i] - mx) * (ys[i] - my)
            sxx += (xs[i] - mx) * (xs[i] - mx)
            syy += (ys[i] - my) * (ys[i] - my)
        }
        guard sxx > 0, syy > 0, sxy > 0, (sxy * sxy) / (sxx * syy) >= minR2 else { return nil }
        return Finding(minutes: Int(minutes), grew: last.bytes - first.bytes)
    }
}

enum CloseVerdict: Equatable {
    case close
    case protected, frontmost, playingAudio, usingMic, pending, declinedToday, notIdleLongEnough, tooSmall, busy
}

enum CloseRules {
    /// Average CPU (over the last 2 minutes) above which an app counts as "doing a long job".
    static let busyCPU = 3.0

    static func verdict(_ g: AppGroup, isProtected: Bool, isPending: Bool, declinedToday: Bool,
                        idleMinutes: Int, minMemoryMB: Int, recentCPU: Double) -> CloseVerdict {
        if isProtected { return .protected }
        if g.isFrontmost { return .frontmost }
        if g.usingMic { return .usingMic }
        if g.playingAudio { return .playingAudio }
        if isPending { return .pending }
        if declinedToday { return .declinedToday }
        if g.idleSeconds < Double(idleMinutes) * 60 { return .notIdleLongEnough }
        if g.footprint < UInt64(minMemoryMB) * 1_048_576 { return .tooSmall }
        if recentCPU > busyCPU { return .busy }
        return .close
    }
}
