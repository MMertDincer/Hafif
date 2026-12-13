import SwiftUI

enum Page { case overview, apps, settings, log, about }

struct PanelView: View {
    let monitor: Monitor
    let closer: AutoCloser
    @State private var page: Page = .overview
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
            .frame(maxHeight: .infinity, alignment: .top)

            if page == .overview || page == .apps {
                Footer(page: $page)
            }
        }
        .frame(width: 360, height: 560)
        .onAppear { monitor.panelVisible = true }
        .onDisappear { monitor.panelVisible = false; page = .overview }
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
        HStack {
            Button { page = back } label: {
                Label(t(back == .overview ? "overview" : "back"), systemImage: "chevron.left")
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
            Spacer()
            Text(title).font(.headline)
            Spacer()
            if let trailing { trailing } else { Color.clear.frame(width: 60, height: 1) }
        }
        .padding(.bottom, 8)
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
                Text(t("used.of", L10n.bytes(s.used), L10n.bytes(s.total)))
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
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
                Text(t("top.apps")).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Button { page = .apps } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "square.grid.2x2")
                        Text(t("all.apps"))
                        Image(systemName: "chevron.right").font(.caption2)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
                .font(.subheadline)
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
        let maxBytes = Double(monitor.groups.first?.footprint ?? 1)
        VStack(spacing: 2) {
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
        VStack(spacing: 8) {
            if settings.inTrial && settings.autoClose {
                HStack(spacing: 6) {
                    Image(systemName: "hourglass").foregroundStyle(.tint)
                    Text(t("trial.banner", settings.trialDaysLeft)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            HStack(spacing: 6) {
                Image(systemName: "sparkles").foregroundStyle(.secondary)
                let today = log.todayClosed
                Text(today.count == 0 ? t("today.none") : t("today.stats", today.count, L10n.bytes(today.bytes)))
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
            }

            Toggle(isOn: Binding(get: { settings.pausedToday }, set: { settings.pausedToday = $0 })) {
                Label(t("pause.today"), systemImage: "pause.circle").font(.callout)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(!settings.autoClose)

            Divider().padding(.vertical, 2)

            HStack(spacing: 8) {
                Button { page = .settings } label: {
                    Label(t("settings"), systemImage: "gearshape")
                }
                .buttonStyle(.plain)
                Spacer()
                IconButton(systemName: "list.bullet.clipboard", help: t("log")) { page = .log }
                IconButton(systemName: "info", help: t("about")) { page = .about }
                IconButton(systemName: "power", help: t("quit.app")) { NSApp.terminate(nil) }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }
}
