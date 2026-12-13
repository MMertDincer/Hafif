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
