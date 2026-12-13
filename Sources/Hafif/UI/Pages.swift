import SwiftUI
import ServiceManagement

// MARK: - Settings

struct SettingsPage: View {
    @Binding var page: Page
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        @Bindable var s = Settings.shared
        VStack(spacing: 0) {
            PageHeader(title: t("set.title"), page: $page)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    section(t("set.general")) {
                        row(t("set.language")) {
                            Picker("", selection: $s.language) {
                                Text(t("set.lang.system")).tag(AppLanguage.system)
                                Text("Türkçe").tag(AppLanguage.tr)
                                Text("English").tag(AppLanguage.en)
                            }
                            .labelsHidden().fixedSize()
                        }
                        row(t("set.design"), note: t("set.design.note")) {
                            Picker("", selection: $s.design) {
                                Text(t("set.design.auto")).tag(DesignStyle.automatic)
                                Text(t("set.design.classic")).tag(DesignStyle.classic)
                            }
                            .labelsHidden().fixedSize()
                        }
                        toggle(t("set.percent"), $s.showPercentInMenuBar)
                        row(t("set.login")) {
                            Toggle("", isOn: $launchAtLogin).labelsHidden()
                                .onChange(of: launchAtLogin) { _, on in
                                    do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                                    catch { launchAtLogin = SMAppService.mainApp.status == .enabled }
                                }
                        }
                    }

                    section(t("set.autoclose"), footer: t("set.protect.note")) {
                        toggle(t("set.autoclose.on"), $s.autoClose)
                        Group {
                            row(t("set.idle")) {
                                Picker("", selection: $s.idleSeconds) {
                                    ForEach(Settings.idleChoices, id: \.self) { sec in
                                        Text(sec < 60 ? t("set.idle.test", sec) : L10n.duration(TimeInterval(sec))).tag(sec)
                                    }
                                }
                                .labelsHidden().fixedSize()
                            }
                            row(t("set.minmem")) {
                                NumberStepper(value: $s.minMemoryMB, range: 0...64_000, step: 100)
                            }
                            toggle(t("set.pressure"), $s.onlyUnderPressure)
                            if s.inTrial {
                                row(t("set.trial.left", s.trialDaysLeft)) {
                                    Button(t("set.trial.end")) { s.trialEndedEarly = true }
                                }
                            }
                        }
                        .disabled(!s.autoClose)
                    }

                    section(t("set.excluded"), accessory: AnyView(AddExcludedMenu())) {
                        if s.excluded.isEmpty {
                            Text(t("set.excluded.empty")).foregroundStyle(.secondary)
                        }
                        ForEach(s.excluded, id: \.self) { id in
                            row(appName(for: id)) {
                                Button { s.toggleExcluded(id) } label: { Image(systemName: "minus.circle.fill") }
                                    .buttonStyle(.plain).foregroundStyle(.secondary)
                            }
                        }
                    }

                    section(t("set.alerts")) {
                        toggle(t("set.alert.leak"), $s.leakAlerts)
                        toggle(t("set.alert.runaway"), $s.runawayAlerts)
                        toggle(t("set.alert.swap"), $s.swapAlerts)
                        row(t("set.swap.threshold"), note: t("set.swap.note")) {
                            NumberStepper(value: Binding(get: { Int(s.swapThresholdGB) }, set: { s.swapThresholdGB = Double($0) }),
                                          range: 1...128, step: 1)
                        }
                        .disabled(!s.swapAlerts)
                    }
                }
                .font(.callout)
                .toggleStyle(.switch)
                .controlSize(.small)
                .padding(.bottom, 4)
            }
            .scrollIndicators(.never)
        }
        // The menu bar panel is key but Hafif isn't the active app, so typed keys would go to the app
        // in front. Activate while Settings (which has text fields) is open; PanelView gives focus back.
        .onAppear { PanelFocus.activate() }
    }

    // MARK: building blocks

    private func section<C: View>(_ title: String, footer: String? = nil, accessory: AnyView? = nil,
                                  @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                if let accessory { accessory }
            }
            .padding(.horizontal, 4)
            VStack(alignment: .leading, spacing: 0) {
                _VariadicView.Tree(DividedLayout()) { content() }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface(cornerRadius: 14)
            if let footer {
                Text(footer).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }

    private func row<C: View>(_ label: String, note: String? = nil, @ViewBuilder control: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(label).lineLimit(1)
                Spacer(minLength: 8)
                control()
            }
            if let note { Text(note).font(.caption2).foregroundStyle(.secondary) }
        }
        .padding(.vertical, 7)
    }

    private func toggle(_ label: String, _ binding: Binding<Bool>) -> some View {
        row(label) { Toggle("", isOn: binding).labelsHidden() }
    }

    private func appName(for bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}

/// A number you can both type and nudge with the arrows. Typed values are clamped to `range`.
struct NumberStepper: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int

    var body: some View {
        HStack(spacing: 4) {
            TextField("", value: Binding(get: { value }, set: { value = min(max($0, range.lowerBound), range.upperBound) }),
                      format: .number.grouping(.never))
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .frame(width: 58)
            Stepper("", value: $value, in: range, step: step).labelsHidden()
        }
    }
}

/// "+" next to the "Never closed" title: pick a running app, or any app from disk.
struct AddExcludedMenu: View {
    private var settings: Settings { .shared }

    private var candidates: [NSRunningApplication] {
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .filter { app in
                guard let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier,
                      !AutoCloser.builtInProtected.contains(id), !settings.isExcluded(id) else { return false }
                return seen.insert(id).inserted
            }
            .sorted { ($0.localizedName ?? "") .localizedCompare($1.localizedName ?? "") == .orderedAscending }
    }

    var body: some View {
        Menu {
            Section(t("set.excluded.running")) {
                let apps = candidates
                if apps.isEmpty { Text(t("set.excluded.none")) }
                ForEach(apps, id: \.processIdentifier) { app in
                    Button {
                        if let id = app.bundleIdentifier { settings.toggleExcluded(id) }
                    } label: {
                        if let icon = app.icon {
                            Image(nsImage: Self.small(icon))
                        }
                        Text(app.localizedName ?? app.bundleIdentifier ?? "?")
                    }
                }
            }
            Divider()
            Button(t("set.excluded.other")) { chooseFromDisk() }
        } label: {
            Image(systemName: "plus").font(.system(size: 11, weight: .bold))
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .circleControl()
        .hoverHighlight(Circle(), scale: 1.1)
        .tooltip(t("set.excluded.add"), placement: .aboveTrailing)
        .fixedSize()
    }

    private static func small(_ img: NSImage) -> NSImage {
        let copy = img.copy() as! NSImage
        copy.size = NSSize(width: 16, height: 16)
        return copy
    }

    private func chooseFromDisk() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        PanelFocus.keepActive = true
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { resp in
            PanelFocus.keepActive = false
            guard resp == .OK else { return }
            for url in panel.urls {
                if let id = Bundle(url: url)?.bundleIdentifier, !Settings.shared.isExcluded(id) {
                    Settings.shared.toggleExcluded(id)
                }
            }
        }
    }
}

/// Activates Hafif while the panel needs the keyboard, then hands focus back to the previous app.
@MainActor
enum PanelFocus {
    private static var activatedByUs = false
    /// Set while an Open panel is up, so closing the menu bar panel doesn't hide it.
    static var keepActive = false

    static func activate() {
        // NSApp.isActive can already read true for the menu bar panel while another app keeps the keyboard.
        activatedByUs = true
        NSApp.activate(ignoringOtherApps: true)
    }

    static func panelClosed() {
        guard activatedByUs, !keepActive else { return }
        activatedByUs = false
        NSApp.hide(nil)
    }
}

/// Puts a thin divider between the rows of a settings section, like System Settings.
private struct DividedLayout: _VariadicView_MultiViewRoot {
    @ViewBuilder
    func body(children: _VariadicView.Children) -> some View {
        let last = children.last?.id
        ForEach(children) { child in
            child
            if child.id != last { Divider().opacity(0.6) }
        }
    }
}

// MARK: - Log

struct LogPage: View {
    @Binding var page: Page
    private var log: ActivityLog { .shared }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: t("log.title"), page: $page,
                       trailing: AnyView(PillButton(title: t("log.clear")) { log.clear() }.disabled(log.entries.isEmpty)))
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
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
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
