import SwiftUI

@main
struct HafifApp: App {
    @State private var monitor: Monitor
    private let closer: AutoCloser

    init() {
        if CommandLine.arguments.contains("--dump") { Self.dumpAndExit() }

        let m = Monitor()
        let c = AutoCloser(monitor: m)
        m.onSample = { [weak c] in c?.tick() }
        _monitor = State(initialValue: m)
        closer = c
        m.start()
        Notifier.requestPermission()

        // Development aid: `Hafif --preview` also shows the panel in a normal window for screenshots.
        if CommandLine.arguments.contains("--preview") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { Self.showPreviewWindow(m, c) }
        }
    }

    @MainActor private static var previewWindow: NSWindow?
    @MainActor private static func showPreviewWindow(_ m: Monitor, _ c: AutoCloser) {
        let host = NSHostingView(rootView: PanelView(monitor: m, closer: c).background(.thinMaterial))
        let w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 360, height: 560),
                         styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true
        w.title = "Hafif"
        w.contentView = host
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        previewWindow = w
        print("PREVIEW_WINDOW \(w.windowNumber)")
        fflush(stdout)
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView(monitor: monitor, closer: closer)
        } label: {
            MenuBarLabel(monitor: monitor)
        }
        .menuBarExtraStyle(.window)
    }

    /// `Hafif --dump`: prints the per-app grouping once, to compare against Activity Monitor.
    @MainActor private static func dumpAndExit() -> Never {
        let m = Monitor()
        m.sampleNow()
        Thread.sleep(forTimeInterval: 1)
        m.sampleNow()
        let s = m.system
        print("used \(L10n.bytes(s.used)) / \(L10n.bytes(s.total))  swap \(L10n.bytes(s.swapUsed))  pressure \(s.pressure)")
        for g in m.groups {
            let flags = [g.playingAudio ? "AUDIO" : "", g.usingMic ? "MIC" : "", g.isFrontmost ? "FRONT" : ""].filter { !$0.isEmpty }.joined(separator: ",")
            print(String(format: "%-28@ %9@  %3d procs  cpu %5.1f%%  %@", g.name as NSString, L10n.bytes(g.footprint) as NSString, g.processCount, g.cpuPercent, flags as NSString))
        }
        exit(0)
    }
}

struct MenuBarLabel: View {
    let monitor: Monitor

    var body: some View {
        let s = monitor.system
        HStack(spacing: 3) {
            Image(systemName: s.pressure == .normal ? "memorychip" : "memorychip.fill")
            if Settings.shared.showPercentInMenuBar {
                Text(L10n.percent(s.usedFraction)).monospacedDigit()
            }
        }
    }
}
