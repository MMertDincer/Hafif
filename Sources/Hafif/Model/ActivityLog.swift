import Foundation
import Observation
import UserNotifications

struct LogEntry: Codable, Identifiable {
    enum Kind: String, Codable { case closed, manual, wouldClose, declined, warning }
    var id = UUID()
    var date = Date()
    let kind: Kind
    let appName: String
    var bundleID: String? = nil
    var bytes: UInt64 = 0
    var detail: String = ""
}

/// Persistent record of what Hafif did (or would have done) – stored as JSON in Application Support.
@Observable
final class ActivityLog {
    static let shared = ActivityLog()
    private(set) var entries: [LogEntry] = []

    private let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Hafif", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("log.json")
    }()

    private init() {
        if let data = try? Data(contentsOf: url),
           let list = try? JSONDecoder().decode([LogEntry].self, from: data) {
            entries = list
        }
    }

    func add(_ e: LogEntry) {
        entries.insert(e, at: 0)
        if entries.count > 500 { entries.removeLast(entries.count - 500) }
        save()
    }

    func clear() { entries.removeAll(); save() }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) { try? data.write(to: url, options: .atomic) }
    }

    var todayClosed: (count: Int, bytes: UInt64) {
        let today = entries.filter { ($0.kind == .closed || $0.kind == .manual) && Calendar.current.isDateInToday($0.date) }
        return (today.count, today.reduce(0) { $0 + $1.bytes })
    }
}

enum Notifier {
    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func send(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }
}
