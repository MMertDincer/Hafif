import SwiftUI
import ServiceManagement

// MARK: - Settings

struct SettingsPage: View {
    @Binding var page: Page
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    private var s: Settings { .shared }

    var body: some View {
        @Bindable var s = Settings.shared
        VStack(spacing: 0) {
            PageHeader(title: t("set.title"), page: $page)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    section(t("set.general")) {
                        Picker(t("set.language"), selection: $s.language) {
                            Text(t("set.lang.system")).tag(AppLanguage.system)
                            Text("Türkçe").tag(AppLanguage.tr)
                            Text("English").tag(AppLanguage.en)
                        }
                        Picker(t("set.design"), selection: $s.design) {
                            Text(t("set.design.auto")).tag(DesignStyle.automatic)
                            Text(t("set.design.classic")).tag(DesignStyle.classic)
                        }
                        Text(t("set.design.note")).font(.caption).foregroundStyle(.secondary)
                        Toggle(t("set.percent"), isOn: $s.showPercentInMenuBar)
                        Toggle(t("set.login"), isOn: $launchAtLogin)
                            .onChange(of: launchAtLogin) { _, on in
                                do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                                catch { launchAtLogin = SMAppService.mainApp.status == .enabled }
                            }
                    }

                    section(t("set.autoclose")) {
                        Toggle(t("set.autoclose.on"), isOn: $s.autoClose)
                        Stepper(t("set.idle", s.idleMinutes), value: $s.idleMinutes, in: 10...480, step: 10)
                        Stepper(t("set.minmem", s.minMemoryMB), value: $s.minMemoryMB, in: 0...4000, step: 100)
                        Toggle(t("set.pressure"), isOn: $s.onlyUnderPressure)
                        if s.inTrial {
                            HStack {
                                Text(t("set.trial.left", s.trialDaysLeft)).font(.caption)
                                Spacer()
                                Button(t("set.trial.end")) { s.trialEndedEarly = true }.controlSize(.small)
                            }
                        } else {
                            Text(t("set.trial.over")).font(.caption).foregroundStyle(.secondary)
                        }
                        Text(t("set.protect.note")).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .disabled(false)

                    section(t("set.excluded")) {
                        if s.excluded.isEmpty {
                            Text(t("set.excluded.empty")).font(.caption).foregroundStyle(.secondary)
                        }
                        ForEach(s.excluded, id: \.self) { id in
                            HStack {
                                Text(appName(for: id)).lineLimit(1)
                                Spacer()
                                Button { s.toggleExcluded(id) } label: { Image(systemName: "minus.circle.fill") }
                                    .buttonStyle(.plain).foregroundStyle(.secondary)
                            }
                        }
                    }

                    section(t("set.alerts")) {
                        Toggle(t("set.alert.leak"), isOn: $s.leakAlerts)
                        Toggle(t("set.alert.runaway"), isOn: $s.runawayAlerts)
                        Toggle(t("set.alert.swap"), isOn: $s.swapAlerts)
                        Stepper(t("set.swap.threshold", s.swapThresholdGB), value: $s.swapThresholdGB, in: 1...20, step: 1)
                            .disabled(!s.swapAlerts)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.small)
            }
            .scrollIndicators(.never)
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 8) { content() }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surface(cornerRadius: 14)
        }
    }

    private func appName(for bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}

// MARK: - Log

struct LogPage: View {
    @Binding var page: Page
    private var log: ActivityLog { .shared }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: t("log.title"), page: $page,
                       trailing: AnyView(Button(t("log.clear")) { log.clear() }
                           .buttonStyle(.plain).foregroundStyle(.tint).disabled(log.entries.isEmpty)))
            if log.entries.isEmpty {
                Spacer()
                Text(t("log.empty")).foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(log.entries) { e in row(e) }
                    }
                    .padding(6)
                    .surface(cornerRadius: 14)
                }
                .scrollIndicators(.never)
            }
        }
    }

    private func row(_ e: LogEntry) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon(e.kind)).foregroundStyle(color(e.kind)).frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(e.appName).font(.callout.weight(.medium)).lineLimit(1)
                    Spacer()
                    Text(e.date, format: .dateTime.day().month(.abbreviated).hour().minute())
                        .font(.caption2).foregroundStyle(.secondary)
                }
                Text(label(e.kind) + (e.detail.isEmpty ? "" : " · " + e.detail))
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
    }

    private func label(_ k: LogEntry.Kind) -> String {
        switch k {
        case .closed: t("log.closed")
        case .manual: t("log.manual")
        case .wouldClose: t("log.would")
        case .declined: t("log.declined")
        case .warning: t("log.warning")
        }
    }
    private func icon(_ k: LogEntry.Kind) -> String {
        switch k {
        case .closed, .manual: "checkmark.circle.fill"
        case .wouldClose: "hourglass"
        case .declined: "hand.raised.fill"
        case .warning: "exclamationmark.triangle.fill"
        }
    }
    private func color(_ k: LogEntry.Kind) -> Color {
        switch k {
        case .closed, .manual: .green
        case .wouldClose: .blue
        case .declined: .secondary
        case .warning: .orange
        }
    }
}

// MARK: - About

struct AboutPage: View {
    @Binding var page: Page

    var body: some View {
        VStack(spacing: 14) {
            PageHeader(title: t("about"), page: $page)
            Image(systemName: "memorychip.fill")
                .font(.system(size: 44))
                .foregroundStyle(.tint)
                .padding(18)
                .surface(cornerRadius: 22)
            Text("Hafif").font(.title.weight(.semibold))
            Text(t("about.version", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"))
                .foregroundStyle(.secondary)
            Text(t("about.text"))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
            Spacer()
        }
    }
}
