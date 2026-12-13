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
        print("--- background total \(L10n.bytes(m.backgroundTotal))  wired \(L10n.bytes(s.wired))  compressed \(L10n.bytes(s.compressed))")
        for b in m.background { print("  \(b.name)  \(L10n.bytes(b.footprint))  \(b.processCount) procs") }
        exit(0)
    }
}

struct MenuBarLabel: View {
    let monitor: Monitor
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let s = monitor.system
        if Settings.shared.showPercentInMenuBar && Settings.shared.colorPercent {
            // Menu bar labels drop text colors and show only one image, so icon and colored
            // percentage are drawn together into a single image.
            Image(nsImage: MenuBarIcon.coloredLabel(fraction: s.usedFraction, text: L10n.percent(s.usedFraction),
                                                    color: s.pressure.nsColor, dark: scheme == .dark))
        } else {
            HStack(spacing: 3) {
                Image(nsImage: MenuBarIcon.image(fraction: s.usedFraction))
                if Settings.shared.showPercentInMenuBar {
                    Text(L10n.percent(s.usedFraction)).monospacedDigit()
                }
            }
        }
    }
}

/// Hafif's own mark for the menu bar: a leaf inside a ring whose arc shows how full RAM is.
/// Drawn as a template image so macOS tints it correctly in light/dark menu bars.
enum MenuBarIcon {
    private static var cache: (Int, NSImage)?
    private static var labelCache: (String, NSImage)?

    static func coloredLabel(fraction: Double, text: String, color: NSColor, dark: Bool) -> NSImage {
        let key = "\(Int((fraction * 40).rounded()))|\(text)|\(color)|\(dark)"
        if let c = labelCache, c.0 == key { return c.1 }

        let icon = image(fraction: fraction)
        let ink: NSColor = dark ? .white : .black
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        let str = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        let ts = str.size()
        let gap: CGFloat = 4
        let size = NSSize(width: 18 + gap + ceil(ts.width), height: 18)
        let img = NSImage(size: size, flipped: false) { _ in
            // Tint the template icon with the menu bar's text color.
            let tinted = NSImage(size: icon.size, flipped: false) { r in
                icon.draw(in: r)
                ink.set()
                r.fill(using: .sourceAtop)
                return true
            }
            tinted.draw(in: NSRect(x: 0, y: 0, width: 18, height: 18))
            str.draw(at: NSPoint(x: 18 + gap, y: (18 - ts.height) / 2))
            return true
        }
        img.isTemplate = false
        labelCache = (key, img)
        return img
    }

    static func image(fraction: Double) -> NSImage {
        let step = Int((min(max(fraction, 0), 1) * 40).rounded())   // 2.5 % steps; avoids redrawing every sample
        if let c = cache, c.0 == step { return c.1 }

        let size = NSSize(width: 18, height: 18)
        let img = NSImage(size: size, flipped: false) { _ in
            let c = NSPoint(x: 9, y: 9), r: CGFloat = 7.4, lw: CGFloat = 1.7

            let track = NSBezierPath()
            track.appendArc(withCenter: c, radius: r, startAngle: 0, endAngle: 360)
            track.lineWidth = lw
            NSColor.black.withAlphaComponent(0.3).setStroke()
            track.stroke()

            if step > 0 {
                let arc = NSBezierPath()
                arc.appendArc(withCenter: c, radius: r, startAngle: 90,
                              endAngle: 90 - 360 * CGFloat(step) / 40, clockwise: true)
                arc.lineWidth = lw
                arc.lineCapStyle = .round
                NSColor.black.setStroke()
                arc.stroke()
            }

            if let leaf = NSImage(systemSymbolName: "leaf.fill", accessibilityDescription: "Hafif")?
                .withSymbolConfiguration(.init(pointSize: 7.5, weight: .bold)) {
                let ls = leaf.size
                leaf.draw(in: NSRect(x: c.x - ls.width / 2, y: c.y - ls.height / 2, width: ls.width, height: ls.height))
            }
            return true
        }
        img.isTemplate = true
        cache = (step, img)
        return img
    }
}
