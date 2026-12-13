import SwiftUI

struct AppRow: View {
    let group: AppGroup
    let maxBytes: Double
    let closer: AutoCloser
    let cpu: Double
    @State private var hovering = false

    private var protected: Bool { closer.isProtected(group) }

    var body: some View {
        HStack(spacing: 10) {
            AppIcon(url: group.bundleURL, pid: group.pid)
                .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(group.name).font(.body.weight(.medium)).lineLimit(1)
                status
            }

            Spacer(minLength: 8)

            if hovering {
                HStack(spacing: 6) {
                    if let id = group.bundleID, !AutoCloser.builtInProtected.contains(id) {
                        let never = Settings.shared.isExcluded(id)
                        IconButton(systemName: never ? "lock.fill" : "lock.open", help: t(never ? "tip.allow" : "tip.never"),
                                   tip: .aboveTrailing) {
                            Settings.shared.toggleExcluded(id)
                        }
                    }
                    IconButton(systemName: "arrow.clockwise", help: t("tip.restart", group.name), tip: .aboveTrailing) {
                        closer.quit(group, manual: true, relaunch: true)
                    }
                    IconButton(systemName: "xmark", help: t("tip.quit", group.name), tip: .aboveTrailing) {
                        closer.quit(group, manual: true)
                    }
                }
                .transition(.opacity)
            } else {
                VStack(alignment: .trailing, spacing: 5) {
                    Text(L10n.bytes(group.footprint))
                        .font(.callout.weight(.medium))
                        .monospacedDigit()
                    UsageBar(fraction: Double(group.footprint) / max(maxBytes, 1))
                        .frame(width: 80)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.primary.opacity(hovering ? 0.07 : 0))
        )
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
        .contextMenu {
            Button(t("action.quit")) { closer.quit(group, manual: true) }
            Button(t("action.restart")) { closer.quit(group, manual: true, relaunch: true) }
            if let id = group.bundleID, !AutoCloser.builtInProtected.contains(id) {
                Divider()
                Button(Settings.shared.isExcluded(id) ? t("action.allow") : t("action.never")) {
                    Settings.shared.toggleExcluded(id)
                }
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        HStack(spacing: 4) {
            if group.usingMic {
                dot(.red); Text(t("status.mic"))
            } else if group.playingAudio {
                dot(.blue); Text(t("status.audio"))
            } else if group.isFrontmost {
                dot(.green); Text(t("status.front"))
            } else if cpu > 3 {
                dot(.orange); Text(t("status.busy", cpu))
            } else if group.idleSeconds < 60 {
                Text(t("status.recent"))
            } else {
                Text(t("status.idle", L10n.duration(group.idleSeconds)))
            }
            if protected {
                Image(systemName: "lock.fill").font(.system(size: 8)).help(t("status.never"))
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private func dot(_ c: Color) -> some View { Circle().fill(c).frame(width: 6, height: 6) }
}

struct AppIcon: View {
    let url: URL?
    let pid: pid_t

    var body: some View {
        if let img = NSRunningApplication(processIdentifier: pid)?.icon ?? url.map({ NSWorkspace.shared.icon(forFile: $0.path) }) {
            Image(nsImage: img).resizable().interpolation(.high)
        } else {
            Image(systemName: "app.dashed").resizable().foregroundStyle(.secondary)
        }
    }
}

/// Collapsible "System & background" section at the bottom of the app list. Informational only:
/// no quit/restart buttons and no context menu, because none of this can be closed safely.
struct BackgroundSection: View {
    let monitor: Monitor
    let maxBytes: Double
    @State private var expanded = false
    @State private var chevronDown = false
    @State private var rowsVisible = false
    @State private var hovering = false

    /// The menu bar window can't animate its own size, so the layout change itself must be instant;
    /// only things that don't move (chevron, rows fading in place) are animated.
    private func toggle() {
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) { expanded.toggle(); rowsVisible = false }
        withAnimation(.snappy(duration: 0.22)) { chevronDown = expanded }
        if expanded {
            DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.2)) { rowsVisible = true } }
        }
    }

    var body: some View {
        let s = monitor.system
        VStack(spacing: 2) {
            Button { toggle() } label: {
                HStack(spacing: 10) {
                    Image(systemName: "gearshape.2.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.primary.opacity(0.08)))
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(t("bg.title")).font(.body.weight(.medium)).lineLimit(1)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.secondary)
                                .rotationEffect(.degrees(chevronDown ? 90 : 0))
                        }
                        Text(t("bg.subtitle")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 5) {
                        Text(L10n.bytes(monitor.backgroundTotal)).font(.callout.weight(.medium)).monospacedDigit()
                        UsageBar(fraction: Double(monitor.backgroundTotal) / max(maxBytes, 1), color: .gray)
                            .frame(width: 80)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.primary.opacity(hovering ? 0.07 : 0)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }

            if expanded {
                VStack(spacing: 0) {
                    let listed = monitor.background.reduce(0) { $0 + $1.footprint }
                    let fixed = s.wired + s.compressed
                    let rest = monitor.backgroundTotal > listed + fixed ? monitor.backgroundTotal - listed - fixed : 0

                    subRow(t("bg.kernel"), t("bg.kernel.sub"), s.wired)
                    subRow(t("bg.compressed"), t("bg.compressed.sub"), s.compressed)
                    ForEach(monitor.background) { b in
                        subRow(b.name, t("processes", b.processCount), b.footprint)
                    }
                    if rest > 0 { subRow(t("bg.more"), t("bg.more.sub"), rest) }
                }
                .padding(.leading, 40)
                .opacity(rowsVisible ? 1 : 0)
            }
        }
    }

    private func subRow(_ title: String, _ sub: String, _ bytes: UInt64) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.callout).lineLimit(1)
                Text(sub).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(L10n.bytes(bytes)).font(.caption.weight(.medium)).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
    }
}
