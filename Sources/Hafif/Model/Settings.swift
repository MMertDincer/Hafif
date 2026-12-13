import Foundation
import Observation

enum AppLanguage: String, CaseIterable, Identifiable {
    case system, tr, en
    var id: String { rawValue }
}

enum DesignStyle: String, CaseIterable, Identifiable {
    case automatic, classic
    var id: String { rawValue }
}

@Observable
final class Settings {
    static let shared = Settings()
    private let d = UserDefaults.standard

    var language: AppLanguage { didSet { d.set(language.rawValue, forKey: "language") } }
    var design: DesignStyle { didSet { d.set(design.rawValue, forKey: "design") } }
    var autoClose: Bool { didSet { d.set(autoClose, forKey: "autoClose") } }
    /// How long an app must sit unused before it may be closed.
    var idleSeconds: Int { didSet { d.set(idleSeconds, forKey: "idleSeconds") } }
    static let idleChoices = [15 * 60, 30 * 60, 45 * 60, 3600, 2 * 3600, 3 * 3600, 4 * 3600, 8 * 3600]
    var minMemoryMB: Int { didSet { d.set(minMemoryMB, forKey: "minMemoryMB") } }
    var onlyUnderPressure: Bool { didSet { d.set(onlyUnderPressure, forKey: "onlyUnderPressure") } }
    var excluded: [String] { didSet { d.set(excluded, forKey: "excluded") } }
    var leakAlerts: Bool { didSet { d.set(leakAlerts, forKey: "leakAlerts") } }
    var runawayAlerts: Bool { didSet { d.set(runawayAlerts, forKey: "runawayAlerts") } }
    var swapAlerts: Bool { didSet { d.set(swapAlerts, forKey: "swapAlerts") } }
    var swapThresholdGB: Double { didSet { d.set(swapThresholdGB, forKey: "swapThresholdGB") } }
    var showPercentInMenuBar: Bool { didSet { d.set(showPercentInMenuBar, forKey: "showPercent") } }
    /// Tint the menu bar percentage green / orange / red by memory pressure.
    var colorPercent: Bool { didSet { d.set(colorPercent, forKey: "colorPercent") } }
    var pausedDay: Date? { didSet { d.set(pausedDay, forKey: "pausedDay") } }
    var trialEndedEarly: Bool { didSet { d.set(trialEndedEarly, forKey: "trialEndedEarly") } }
    let installDate: Date

    static let trialDays = 7

    private init() {
        d.register(defaults: [
            "language": AppLanguage.system.rawValue,
            "design": DesignStyle.automatic.rawValue,
            "autoClose": true,
            "idleMinutes": 60,
            "minMemoryMB": 300,
            "onlyUnderPressure": false,
            "leakAlerts": true,
            "runawayAlerts": true,
            "swapAlerts": true,
            "swapThresholdGB": 3.0,
            "showPercent": true,
            "colorPercent": false,
            "trialEndedEarly": false,
        ])
        language = AppLanguage(rawValue: d.string(forKey: "language") ?? "") ?? .system
        design = DesignStyle(rawValue: d.string(forKey: "design") ?? "") ?? .automatic
        autoClose = d.bool(forKey: "autoClose")
        // Older builds stored minutes under "idleMinutes".
        // The 10-second test option is gone; snap anything else onto the nearest real choice.
        let storedIdle = d.object(forKey: "idleSeconds") as? Int ?? d.integer(forKey: "idleMinutes") * 60
        idleSeconds = Settings.idleChoices.min { abs($0 - storedIdle) < abs($1 - storedIdle) } ?? 3600
        minMemoryMB = d.integer(forKey: "minMemoryMB")
        onlyUnderPressure = d.bool(forKey: "onlyUnderPressure")
        excluded = d.stringArray(forKey: "excluded") ?? []
        leakAlerts = d.bool(forKey: "leakAlerts")
        runawayAlerts = d.bool(forKey: "runawayAlerts")
        swapAlerts = d.bool(forKey: "swapAlerts")
        swapThresholdGB = d.double(forKey: "swapThresholdGB")
        showPercentInMenuBar = d.bool(forKey: "showPercent")
        colorPercent = d.bool(forKey: "colorPercent")
        pausedDay = d.object(forKey: "pausedDay") as? Date
        trialEndedEarly = d.bool(forKey: "trialEndedEarly")

        if let date = d.object(forKey: "installDate") as? Date {
            installDate = date
        } else {
            installDate = Date()
            d.set(installDate, forKey: "installDate")
        }
    }

    // MARK: derived

    var pausedToday: Bool {
        get { pausedDay.map { Calendar.current.isDateInToday($0) } ?? false }
        set { pausedDay = newValue ? Date() : nil }
    }

    /// Days left in the "only record, never close" first week. 0 means the trial is over.
    var trialDaysLeft: Int {
        if trialEndedEarly { return 0 }
        let end = Calendar.current.date(byAdding: .day, value: Settings.trialDays, to: installDate) ?? installDate
        let secs = end.timeIntervalSinceNow
        return secs <= 0 ? 0 : Int(ceil(secs / 86_400))
    }
    var inTrial: Bool { trialDaysLeft > 0 }

    func isExcluded(_ bundleID: String?) -> Bool {
        guard let id = bundleID else { return false }
        return excluded.contains(id)
    }

    func toggleExcluded(_ bundleID: String) {
        if let i = excluded.firstIndex(of: bundleID) { excluded.remove(at: i) } else { excluded.append(bundleID) }
    }

    var resolvedLanguage: AppLanguage {
        if language != .system { return language }
        let pref = Locale.preferredLanguages.first ?? "en"
        return pref.hasPrefix("tr") ? .tr : .en
    }

    var useGlass: Bool {
        guard design == .automatic else { return false }
        if #available(macOS 26, *) { return true }
        return false
    }
}
