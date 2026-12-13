import XCTest
@testable import Hafif

final class CloseRulesTests: XCTestCase {
    /// An app that should be closed under the default rules (60 min idle, 300 MB).
    private func idleApp(_ edit: (inout AppGroup) -> Void = { _ in }) -> AppGroup {
        var g = AppGroup(id: "com.example.app", pid: 42, name: "Example", bundleID: "com.example.app", bundleURL: nil)
        g.footprint = 800 * 1_048_576
        g.idleSeconds = 2 * 3600
        edit(&g)
        return g
    }

    private func verdict(_ g: AppGroup, protected: Bool = false, pending: Bool = false, declined: Bool = false,
                         cpu: Double = 0) -> CloseVerdict {
        CloseRules.verdict(g, isProtected: protected, isPending: pending, declinedToday: declined,
                           idleSeconds: 3600, minMemoryMB: 300, recentCPU: cpu)
    }

    func testIdleHeavyAppIsClosed() {
        XCTAssertEqual(verdict(idleApp()), .close)
    }

    func testProtectedAppIsKept() {
        XCTAssertEqual(verdict(idleApp(), protected: true), .protected)
    }

    func testFrontmostAppIsKept() {
        XCTAssertEqual(verdict(idleApp { $0.isFrontmost = true }), .frontmost)
    }

    func testAppPlayingAudioIsKept() {
        XCTAssertEqual(verdict(idleApp { $0.playingAudio = true }), .playingAudio)
    }

    func testAppUsingMicIsKept() {
        XCTAssertEqual(verdict(idleApp { $0.usingMic = true }), .usingMic)
    }

    func testAppAlreadyBeingQuitIsSkipped() {
        XCTAssertEqual(verdict(idleApp(), pending: true), .pending)
    }

    func testAppThatDeclinedTodayIsNotRetried() {
        XCTAssertEqual(verdict(idleApp(), declined: true), .declinedToday)
    }

    func testRecentlyUsedAppIsKept() {
        XCTAssertEqual(verdict(idleApp { $0.idleSeconds = 59 * 60 }), .notIdleLongEnough)
    }

    func testExactlyAtIdleLimitIsClosed() {
        XCTAssertEqual(verdict(idleApp { $0.idleSeconds = 60 * 60 }), .close)
    }

    func testSmallAppIsNotWorthClosing() {
        XCTAssertEqual(verdict(idleApp { $0.footprint = 200 * 1_048_576 }), .tooSmall)
    }

    func testBusyAppIsKept() {
        XCTAssertEqual(verdict(idleApp(), cpu: 12), .busy)
    }

    func testBuiltInProtectedListCoversFinderAndTerminals() {
        for id in ["com.apple.finder", "com.apple.Terminal", "com.googlecode.iterm2", "us.zoom.xos"] {
            XCTAssertTrue(AutoCloser.builtInProtected.contains(id), id)
        }
    }

    func testTenSecondTestSettingClosesQuickly() {
        var g = idleApp { $0.footprint = 50 * 1_048_576; $0.idleSeconds = 12 }
        XCTAssertEqual(CloseRules.verdict(g, isProtected: false, isPending: false, declinedToday: false,
                                          idleSeconds: 10, minMemoryMB: 0, recentCPU: 0), .close)
        g.idleSeconds = 8
        XCTAssertEqual(CloseRules.verdict(g, isProtected: false, isPending: false, declinedToday: false,
                                          idleSeconds: 10, minMemoryMB: 0, recentCPU: 0), .notIdleLongEnough)
    }
}
