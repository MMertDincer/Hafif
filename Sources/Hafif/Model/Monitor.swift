import AppKit
import Observation

/// One user-facing app with all of its helper processes rolled in.
struct AppGroup: Identifiable {
    let id: String              // bundle id, or "pid:<n>" for apps without one
    let pid: pid_t
    let name: String
    let bundleID: String?
    let bundleURL: URL?
    var footprint: UInt64 = 0
    var cpuPercent: Double = 0
    var processCount: Int = 0
    var playingAudio = false
    var usingMic = false
    var isFrontmost = false
    var idleSeconds: TimeInterval = 0
}

/// Memory used by things that are not Dock apps (daemons, helpers of menu bar tools, …). Shown, never closable.
struct BackgroundGroup: Identifiable {
    let id: String
    let name: String
    var footprint: UInt64 = 0
    var processCount: Int = 0
}

struct Warning: Identifiable, Equatable {
    enum Kind: String { case leak, runaway, swap }
    let id: String              // dedupe key
    let kind: Kind
    let message: String
    let date: Date
}

@MainActor
@Observable
final class Monitor {
    private(set) var system = SystemMemorySnapshot()
    private(set) var groups: [AppGroup] = []
    private(set) var warnings: [Warning] = []
    /// Largest background (non-app) process groups we can read. Root daemons are not readable without
    /// admin rights, so this list is partial; `backgroundTotal` is the honest remainder instead.
    private(set) var background: [BackgroundGroup] = []

    /// Everything in "used" that the app list doesn't account for: system, daemons, kernel, compression.
    var backgroundTotal: UInt64 {
        let apps = groups.reduce(0) { $0 + $1.footprint }
        return system.used > apps ? system.used - apps : 0
    }

    /// While the panel is open we sample every 2 s; otherwise every 20 s to stay light.
    var panelVisible = false { didSet { if panelVisible != oldValue { start() } } }

    @ObservationIgnored let settings = Settings.shared
    @ObservationIgnored var onSample: (() -> Void)?

    // Internal state
    @ObservationIgnored private var lastCPU: [pid_t: UInt64] = [:]
    @ObservationIgnored private var lastSampleTime: UInt64 = 0
    @ObservationIgnored private var lastActive: [pid_t: Date] = [:]
    @ObservationIgnored private var frontPid: pid_t = 0
    @ObservationIgnored private var memHistory: [String: [(Date, UInt64)]] = [:]
    @ObservationIgnored private var cpuHistory: [String: [(Date, Double)]] = [:]
    @ObservationIgnored private var highCPUSince: [pid_t: Date] = [:]
    @ObservationIgnored private var warned: [String: Date] = [:]
    @ObservationIgnored private var loop: Task<Void, Never>?

    private let ownPid = ProcessInfo.processInfo.processIdentifier

    init() {
        let now = Date()
        let saved = Self.loadLastActive()
        for app in NSWorkspace.shared.runningApplications {
            // Keep idle times across Hafif restarts, as long as it's still the same app launch.
            lastActive[app.processIdentifier] = Self.savedKey(app).flatMap { saved[$0] } ?? now
        }
        frontPid = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        saveLastActive()

        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { self?.activated(app) }
        }
        nc.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { if let p = app?.processIdentifier { self?.lastActive[p] = Date() } }
        }
    }

    func start() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.sampleNow()
                let secs: UInt64 = self.panelVisible ? 2 : 20
                try? await Task.sleep(nanoseconds: secs * 1_000_000_000)
            }
        }
    }

    private func activated(_ app: NSRunningApplication?) {
        // Opening Hafif's own panel activates Hafif; that must not start the idle clock of the app in use.
        if app?.processIdentifier == getpid() { return }
        let now = Date()
        if frontPid != 0 { lastActive[frontPid] = now }
        frontPid = app?.processIdentifier ?? 0
        if frontPid != 0 { lastActive[frontPid] = now }
        saveLastActive()
    }

    // MARK: Idle times that survive a Hafif restart

    private static let lastActiveKey = "lastActive"

    /// "bundleID|launch time": the same app launch gets the same key, a relaunch gets a new one.
    private static func savedKey(_ app: NSRunningApplication) -> String? {
        guard let id = app.bundleIdentifier, let launched = app.launchDate else { return nil }
        return "\(id)|\(Int(launched.timeIntervalSince1970))"
    }

    private static func loadLastActive() -> [String: Date] {
        (UserDefaults.standard.dictionary(forKey: lastActiveKey) as? [String: Double] ?? [:])
            .mapValues { Date(timeIntervalSince1970: $0) }
    }

    private func saveLastActive() {
        var out: [String: Double] = [:]
        for app in NSWorkspace.shared.runningApplications {
            if let key = Self.savedKey(app), let d = lastActive[app.processIdentifier] { out[key] = d.timeIntervalSince1970 }
        }
        UserDefaults.standard.set(out, forKey: Self.lastActiveKey)
    }

    func idleSeconds(for pid: pid_t) -> TimeInterval {
        if pid == frontPid { return 0 }
        return Date().timeIntervalSince(lastActive[pid] ?? Date())
    }

    /// Average CPU of an app over the last `window` seconds.
    func recentCPU(_ id: String, window: TimeInterval = 120) -> Double {
        let cutoff = Date().addingTimeInterval(-window)
        let vals = (cpuHistory[id] ?? []).filter { $0.0 >= cutoff }.map(\.1)
        return vals.isEmpty ? 0 : vals.reduce(0, +) / Double(vals.count)
    }

    // MARK: Sampling

    func sampleNow() {
        let now = Date()
        let nowNs = clock_gettime_nsec_np(CLOCK_MONOTONIC)
        let wallNs = lastSampleTime == 0 ? 0 : nowNs - lastSampleTime
        lastSampleTime = nowNs

        system = SystemMemory.snapshot()
        let procs = ProcInfo.sampleAll()
        let audio = AudioActivity.current()

        // Regular (Dock) apps are the groups.
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != ownPid }
        var appByPid: [pid_t: NSRunningApplication] = [:]
        for a in apps { appByPid[a.processIdentifier] = a }
        let appPids = Set(appByPid.keys)
        let bundlePaths: [(prefix: String, pid: pid_t)] = apps.compactMap { a in a.bundleURL.map { ($0.path + "/", a.processIdentifier) } }

        var parent: [pid_t: pid_t] = [:]
        var pathOf: [pid_t: String] = [:]
        for p in procs { parent[p.pid] = p.ppid; pathOf[p.pid] = p.path }

        func owner(of p: ProcSample) -> pid_t? {
            Grouping.owner(pid: p.pid, responsible: p.responsible, ppid: p.ppid, path: p.path,
                           appPids: appPids, parent: parent, bundlePaths: bundlePaths)
        }

        var bg: [String: BackgroundGroup] = [:]
        var byOwner: [pid_t: AppGroup] = [:]
        for a in apps {
            let pid = a.processIdentifier
            byOwner[pid] = AppGroup(
                id: a.bundleIdentifier ?? "pid:\(pid)", pid: pid,
                name: a.localizedName ?? a.bundleURL?.deletingPathExtension().lastPathComponent ?? "?",
                bundleID: a.bundleIdentifier, bundleURL: a.bundleURL,
                isFrontmost: pid == frontPid, idleSeconds: idleSeconds(for: pid))
        }

        var newCPU: [pid_t: UInt64] = [:]
        var stillHigh = Set<pid_t>()
        for p in procs {
            newCPU[p.pid] = p.cpuNanos
            var cpu = 0.0
            if wallNs > 0, let prev = lastCPU[p.pid], p.cpuNanos >= prev {
                cpu = Double(p.cpuNanos - prev) / Double(wallNs) * 100
            }
            trackRunaway(p, cpu: cpu, now: now, stillHigh: &stillHigh)

            guard let o = owner(of: p) else {
                // Group background processes by the process responsible for them (e.g. all Cursor helpers).
                let name = Grouping.backgroundName(path: pathOf[p.responsible] ?? p.path)
                bg[name, default: BackgroundGroup(id: name, name: name)].footprint += p.footprint
                bg[name]?.processCount += 1
                continue
            }
            byOwner[o]?.footprint += p.footprint
            byOwner[o]?.cpuPercent += cpu
            byOwner[o]?.processCount += 1
            if audio.output.contains(p.pid) { byOwner[o]?.playingAudio = true }
            if audio.input.contains(p.pid) { byOwner[o]?.usingMic = true }
        }
        lastCPU = newCPU
        highCPUSince = highCPUSince.filter { stillHigh.contains($0.key) }

        groups = byOwner.values.sorted { $0.footprint > $1.footprint }
        background = Array(bg.values.sorted { $0.footprint > $1.footprint }.prefix(8))
        updateHistories(now: now)
        checkSwap(now: now)
        warnings.removeAll { now.timeIntervalSince($0.date) > 3600 }
        onSample?()
    }

    private func updateHistories(now: Date) {
        let live = Set(groups.map(\.id))
        memHistory = memHistory.filter { live.contains($0.key) }
        cpuHistory = cpuHistory.filter { live.contains($0.key) }

        for g in groups {
            var cpu = cpuHistory[g.id] ?? []
            cpu.append((now, g.cpuPercent))
            cpu.removeAll { now.timeIntervalSince($0.0) > 300 }
            cpuHistory[g.id] = cpu

            // Memory history: one point every 30 s, last 40 min.
            var mem = memHistory[g.id] ?? []
            if let last = mem.last, now.timeIntervalSince(last.0) < 30 { continue }
            mem.append((now, g.footprint))
            mem.removeAll { now.timeIntervalSince($0.0) > 2400 }
            memHistory[g.id] = mem
            checkLeak(g, history: mem, now: now)
        }
    }

    // MARK: Detectors

    private func checkLeak(_ g: AppGroup, history h: [(Date, UInt64)], now: Date) {
        guard settings.leakAlerts, let origin = h.first?.0 else { return }
        let points = h.map { (t: $0.0.timeIntervalSince(origin), bytes: $0.1) }
        guard let f = LeakDetector.analyze(points, now: now.timeIntervalSince(origin)) else { return }
        raise(.leak, key: "leak:\(g.id)", message: t("warn.leak", g.name, f.minutes, L10n.bytes(f.grew)), now: now)
    }

    /// Runaway = one process above 90 % CPU for 3+ minutes.
    private func trackRunaway(_ p: ProcSample, cpu: Double, now: Date, stillHigh: inout Set<pid_t>) {
        guard cpu >= 90 else { return }
        stillHigh.insert(p.pid)
        let since = highCPUSince[p.pid] ?? now
        highCPUSince[p.pid] = since
        let minutes = Int(now.timeIntervalSince(since) / 60)
        guard settings.runawayAlerts, minutes >= 3 else { return }
        let name = NSRunningApplication(processIdentifier: p.pid)?.localizedName
            ?? (p.path as NSString).lastPathComponent
        raise(.runaway, key: "runaway:\(p.pid)", message: t("warn.runaway", name, minutes, cpu), now: now)
    }

    private func checkSwap(now: Date) {
        guard settings.swapAlerts else { return }
        let limit = UInt64(settings.swapThresholdGB * 1_073_741_824)
        guard system.swapUsed >= limit else { return }
        raise(.swap, key: "swap", message: t("warn.swap", L10n.bytes(system.swapUsed)), now: now)
    }

    /// Shows a warning in the panel and as a notification, at most once an hour per key.
    private func raise(_ kind: Warning.Kind, key: String, message: String, now: Date) {
        if let last = warned[key], now.timeIntervalSince(last) < 3600 { return }
        warned[key] = now
        warnings.removeAll { $0.id == key }
        warnings.insert(Warning(id: key, kind: kind, message: message, date: now), at: 0)
        Notifier.send(title: t("warn.title.\(kind.rawValue)"), body: message)
        ActivityLog.shared.add(.init(kind: .warning, appName: t("warn.title.\(kind.rawValue)"), detail: message))
    }

    func dismiss(_ w: Warning) { warnings.removeAll { $0.id == w.id } }
}
