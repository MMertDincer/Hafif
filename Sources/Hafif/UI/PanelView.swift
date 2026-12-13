import SwiftUI

enum Page { case overview, apps, settings, log, about }

struct PanelView: View {
    let monitor: Monitor
    let closer: AutoCloser
    @State private var page: Page = .overview
    @State private var hoverGeneration = 0
    private var settings: Settings { .shared }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch page {
                case .overview: OverviewPage(monitor: monitor, closer: closer, page: $page)
                case .apps: AppsPage(monitor: monitor, closer: closer, page: $page)
                case .settings: SettingsPage(page: $page)
                case .log: LogPage(page: $page)
                case .about: AboutPage(page: $page)
                }
            }
            .padding(12)
            .frame(maxHeight: page == .overview ? nil : .infinity, alignment: .top)

            if page == .overview || page == .apps {
                Footer(page: $page)
            }
        }
        .frame(width: 360, height: page == .overview ? nil : 560)
        .fixedSize(horizontal: false, vertical: page == .overview)
        .onAppear { monitor.panelVisible = true }
        // Views built before the menu bar window becomes key never get hover events (no highlight,
        // no tooltips). Rebuilding the content once the window is key fixes that.
        .id(hoverGeneration)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            guard let w = note.object as? NSWindow, w.className.contains("MenuBarExtra") else { return }
            hoverGeneration += 1
        }
        .onDisappear { monitor.panelVisible = false; page = .overview; PanelFocus.panelClosed() }
        .environment(\.locale, L10n.locale)
    }
}

// MARK: - Header shared by sub pages

struct PageHeader: View {
    let title: String
    @Binding var page: Page
    var back: Page = .overview
    var trailing: AnyView? = nil

    var body: some View {
        ZStack {
            Text(title).font(.headline)
            HStack {
                IconButton(systemName: "chevron.left", help: t(back == .overview ? "tip.back.overview" : "back"), tip: .below) { page = back }
                Spacer()
                if let trailing { trailing }
            }
        }
        .padding(.bottom, 10)
    }
}

// MARK: - Memory header card

struct MemoryCard: View {
    let monitor: Monitor

    var body: some View {
        let s = monitor.system
        HStack(spacing: 16) {
            Ring(fraction: s.usedFraction, color: s.pressure.color)
                .frame(width: 84, height: 84)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle().fill(s.pressure.color).frame(width: 8, height: 8)
                    Text(s.pressure.label).font(.subheadline.weight(.semibold))
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(L10n.bytes(s.used))
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text(t("used.total", L10n.bytes(s.total)))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 10) {
                    Text(t("swap", L10n.bytes(s.swapUsed)))
                    Text(t("compressed", L10n.bytes(s.compressed)))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .surface(cornerRadius: 18)
    }
}

// MARK: - Overview

struct OverviewPage: View {
    let monitor: Monitor
    let closer: AutoCloser
    @Binding var page: Page

    var body: some View {
        VStack(spacing: 10) {
            MemoryCard(monitor: monitor)

            if !monitor.warnings.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(monitor.warnings) { w in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            Text(w.message).font(.caption).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Button { monitor.dismiss(w) } label: { Image(systemName: "xmark").font(.caption2) }
                                .buttonStyle(.plain).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surface(cornerRadius: 12)
            }

            HStack {
                Text(t("top.apps")).font(.subheadline.weight(.semibold))
                Spacer()
                PillButton(title: t("all.apps"), trailingIcon: "chevron.right") { page = .apps }
            }
            .padding(.horizontal, 4)
            .padding(.top, 2)

            AppList(monitor: monitor, closer: closer, limit: 5)
        }
    }
}

struct AppsPage: View {
    let monitor: Monitor
    let closer: AutoCloser
    @Binding var page: Page

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: t("apps"), page: $page)
            ScrollView {
                AppList(monitor: monitor, closer: closer, limit: nil)
            }
            .scrollIndicators(.never)
        }
    }
}

struct AppList: View {
    let monitor: Monitor
    let closer: AutoCloser
    let limit: Int?

    var body: some View {
        let list = limit.map { Array(monitor.groups.prefix($0)) } ?? monitor.groups
        let maxBytes = Double(max(monitor.groups.first?.footprint ?? 1, monitor.backgroundTotal))
        VStack(spacing: 2) {
            BackgroundSection(monitor: monitor, maxBytes: maxBytes)
            Divider().padding(.horizontal, 8).opacity(0.6)
            ForEach(list) { g in
                AppRow(group: g, maxBytes: maxBytes, closer: closer, cpu: monitor.recentCPU(g.id))
            }
        }
        .padding(6)
        .surface(cornerRadius: 16)
    }
}

// MARK: - Footer

struct Footer: View {
    @Binding var page: Page
    private var settings: Settings { .shared }
    private var log: ActivityLog { .shared }

    var body: some View {
        VStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                if settings.inTrial && settings.autoClose {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "hourglass").foregroundStyle(.blue).frame(width: 16)
                        Text(t("trial.banner", settings.trialDaysLeft)).fixedSize(horizontal: false, vertical: true)
                    }
                }
                TodayButton(page: $page)
                Divider()
                HStack(spacing: 8) {
                    Image(systemName: "pause.circle").frame(width: 16)
                    Text(t("pause.today"))
                    Spacer()
                    Toggle("", isOn: Binding(get: { settings.pausedToday }, set: { settings.pausedToday = $0 }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
                .disabled(!settings.autoClose)
            }
            .font(.caption)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface(cornerRadius: 14)

            HStack(spacing: 8) {
                PillButton(title: t("settings"), leadingIcon: "gearshape") { page = .settings }
                Spacer()
                IconButton(systemName: "list.bullet.clipboard", help: t("tip.log"), tip: .aboveTrailing) { page = .log }
                IconButton(systemName: "info", help: t("about"), tip: .aboveTrailing) { page = .about }
                IconButton(systemName: "power", help: t("tip.power"), tip: .aboveTrailing) { NSApp.terminate(nil) }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 2)
        .padding(.bottom, 12)
    }
}

/// "Today: N closed" line; tapping it opens the activity log.
private struct TodayButton: View {
    @Binding var page: Page
    @State private var hovering = false

    var body: some View {
        let today = ActivityLog.shared.todayClosed
        Button { page = .log } label: {
            HStack(spacing: 8) {
                Image(systemName: "sparkles").foregroundStyle(.green).frame(width: 16)
                Text(today.count == 0 ? t("today.none") : t("today.stats", today.count, L10n.bytes(today.bytes)))
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    .opacity(hovering ? 1 : 0.5)
            }
            .padding(.vertical, 4).padding(.horizontal, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.primary.opacity(hovering ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -6).padding(.vertical, -4)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
    }
}
