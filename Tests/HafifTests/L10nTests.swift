import XCTest
@testable import Hafif

final class L10nTests: XCTestCase {
    private var saved: AppLanguage = .system

    override func setUp() { saved = Settings.shared.language }
    override func tearDown() { Settings.shared.language = saved }

    /// Format conversions of a string in argument order, e.g. "%1$@ … %3$.0f%% … %2$d" -> ["@", "d", "f"].
    private func conversions(_ s: String) -> [String] {
        let re = try! NSRegularExpression(pattern: #"%(?:(\d+)\$)?[-+ 0#]*\d*(?:\.\d+)?(l{0,2}[@dfsu])"#)
        let cleaned = s.replacingOccurrences(of: "%%", with: "")
        let ns = cleaned as NSString
        var list: [(Int, String)] = []
        for (i, m) in re.matches(in: cleaned, range: NSRange(location: 0, length: ns.length)).enumerated() {
            let pos = m.range(at: 1).location != NSNotFound ? Int(ns.substring(with: m.range(at: 1)))! : i + 1
            list.append((pos, ns.substring(with: m.range(at: 2))))
        }
        return list.sorted { $0.0 < $1.0 }.map(\.1)
    }

    func testTurkishAndEnglishTakeTheSameArguments() {
        for (key, pair) in L10n.table {
            XCTAssertEqual(conversions(pair.tr), conversions(pair.en), "format mismatch in \(key)")
        }
    }

    func testNoStringIsEmpty() {
        for (key, pair) in L10n.table {
            XCTAssertFalse(pair.tr.isEmpty, key)
            XCTAssertFalse(pair.en.isEmpty, key)
        }
    }

    func testReorderedEnglishArguments() {
        Settings.shared.language = .en
        XCTAssertEqual(t("warn.leak", "Chrome", 25, "1.2 GB"),
                       "Chrome keeps growing: +1.2 GB in 25 min. Possible memory leak.")
        XCTAssertEqual(t("warn.runaway", "node", 4, 98.6), "node has used 99% CPU for 4 min.")
        Settings.shared.language = .tr
        XCTAssertEqual(t("warn.runaway", "node", 4, 98.6), "node 4 dakikadır %99 CPU kullanıyor.")
    }

    func testTurkishFormatting() {
        Settings.shared.language = .tr
        XCTAssertEqual(L10n.percent(0.79), "%79")
        XCTAssertEqual(L10n.bytes(8_589_934_592), "8,0 GB")
        XCTAssertEqual(L10n.bytes(387 * 1_048_576), "387 MB")
        XCTAssertEqual(L10n.duration(29 * 60), "29 dk")
        XCTAssertEqual(L10n.duration(3 * 3600), "3 sa")
        XCTAssertEqual(t("status.busy", 12.0), "Çalışıyor (%12 CPU)")
    }

    func testEnglishFormatting() {
        Settings.shared.language = .en
        XCTAssertEqual(L10n.percent(0.79), "79%")
        XCTAssertEqual(L10n.bytes(8_589_934_592), "8.0 GB")
        XCTAssertEqual(L10n.duration(2 * 86_400), "2 d")
        XCTAssertEqual(t("status.busy", 12.0), "Working (12% CPU)")
    }

    func testUnknownKeyFallsBackToKey() {
        XCTAssertEqual(t("no.such.key"), "no.such.key")
    }
}
