import AppKit

/// Decides which idle apps may be closed, and closes them politely (never force-quits).
@MainActor
final class AutoCloser {
    private let monitor: Monitor
    private let settings = Settings.shared
    private let log = ActivityLog.shared

    /// Apps that refused to quit today (probably showed a "save changes?" dialog). Not retried until tomorrow.
    private var declinedToday: [String: Date] = [:]
    /// In trial mode, remember which idle stretch we already logged so the log doesn't repeat every minute.
    private var loggedWouldClose: [pid_t: Date] = [:]
    private var pending = Set<pid_t>()
    private var lastRun = Date.distantPast

    /// Apps that must never be closed automatically, whatever the settings say.
    static let builtInProtected: Set<String> = [
        "com.apple.finder", "com.apple.dock", "com.apple.systempreferences", "com.apple.SystemSettings",
        "com.apple.loginwindow", "com.apple.ActivityMonitor",
        // Terminals: quitting them kills running jobs and SSH sessions.
        "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "com.mitchellh.ghostty",
        "net.kovidgoyal.kitty", "io.alacritty",
        // Calls and meetings
        "us.zoom.xos", "com.microsoft.teams2", "com.apple.FaceTime",
    ]

    init(monitor: Monitor) { self.monitor = monitor }

    /// Called after every sample; actually evaluates at most once a minute.
    func tick() {
        let now = Date()
        guard now.timeIntervalSince(lastRun) >= 60 else { return }
        lastRun = now
        declinedToday = declinedToday.filter { Calendar.current.isDateInToday($0.value) }

        guard settings.autoClose, !settings.pausedToday else { return }
        if settings.onlyUnderPressure && monitor.system.pressure == .normal { return }

        for g in monitor.groups where shouldClose(g) {
            if settings.inTrial {
                if loggedWouldClose[g.pid] == nil {
                    loggedWouldClose[g.pid] = now
                    log.add(.init(kind: .wouldClose, appName: g.name, bundleID: g.bundleID, bytes: g.footprint,
                                  detail: t("log.idle.reason", L10n.duration(g.idleSeconds), L10n.bytes(g.footprint))))
                }
            } else {
                quit(g, manual: false)
            }
        }
        // Forget trial notes for apps that became active again.
        loggedWouldClose = loggedWouldClose.filter { monitor.idleSeconds(for: $0.key) > 0 && $0.value > Date().addingTimeInterval(-monitor.idleSeconds(for: $0.key)) }
    }

    func isProtected(_ g: AppGroup) -> Bool {
        if let id = g.bundleID {
            if Self.builtInProtected.contains(id) || settings.isExcluded(id) { return true }
        }
        return false
    }

    /// Why an app is safe from auto-close right now, or nil if it is a candidate.
    func shouldClose(_ g: AppGroup) -> Bool {
        if isProtected(g) || g.isFrontmost || g.playingAudio || g.usingMic { return false }
        if pending.contains(g.pid) { return false }
        if let id = g.bundleID, declinedToday[id] != nil { return false }
        if g.idleSeconds < Double(settings.idleMinutes) * 60 { return false }
        if g.footprint < UInt64(settings.minMemoryMB) * 1_048_576 { return false }
        // "Doing a long job": averaged more than 3 % CPU over the last 2 minutes.
        if monitor.recentCPU(g.id) > 3 { return false }
        return true
    }

    /// Asks the app to quit the normal way (same as ⌘Q). If it is still running after 10 s it probably
    /// asked the user about unsaved work, so we leave it alone for the rest of the day.
    func quit(_ g: AppGroup, manual: Bool, relaunch: Bool = false) {
        guard let app = NSRunningApplication(processIdentifier: g.pid), !pending.contains(g.pid) else { return }
        pending.insert(g.pid)
        let freed = g.footprint
        app.terminate()

        Task { @MainActor in
            for _ in 0..<20 {
                try? await Task.sleep(nanoseconds: 500_000_000)
                if app.isTerminated { break }
            }
            pending.remove(g.pid)
            if app.isTerminated {
                log.add(.init(kind: manual ? .manual : .closed, appName: g.name, bundleID: g.bundleID, bytes: freed,
                              detail: manual ? "" : t("log.idle.reason", L10n.duration(g.idleSeconds), L10n.bytes(freed))))
                if relaunch, let url = g.bundleURL {
                    let cfg = NSWorkspace.OpenConfiguration()
                    cfg.activates = false
                    NSWorkspace.shared.openApplication(at: url, configuration: cfg) { _, _ in }
                }
            } else if !manual {
                if let id = g.bundleID { declinedToday[id] = Date() }
                log.add(.init(kind: .declined, appName: g.name, bundleID: g.bundleID, detail: t("log.declined.reason")))
            }
            monitor.sampleNow()
        }
    }
}
