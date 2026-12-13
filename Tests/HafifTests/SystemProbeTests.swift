import XCTest
@testable import Hafif

/// Smoke tests against the real system: they check that the macOS calls work and return sane numbers.
final class SystemProbeTests: XCTestCase {
    func testSeesOwnProcessWithMemory() {
        let me = ProcessInfo.processInfo.processIdentifier
        let all = ProcInfo.sampleAll()
        XCTAssertGreaterThan(all.count, 50, "should see many processes")
        let own = all.first { $0.pid == me }
        XCTAssertNotNil(own)
        XCTAssertGreaterThan(own?.footprint ?? 0, 1_048_576)
        XCTAssertFalse(own?.path.isEmpty ?? true)
    }

    func testCPUTimeIncreases() {
        let me = ProcessInfo.processInfo.processIdentifier
        let before = ProcInfo.sample(me)!.cpuNanos
        var x = 0.0
        for i in 0..<3_000_000 { x += sin(Double(i)) }
        XCTAssertNotEqual(x, 0.123)
        XCTAssertGreaterThan(ProcInfo.sample(me)!.cpuNanos, before)
    }

    func testSystemMemoryIsSane() {
        let s = SystemMemory.snapshot()
        XCTAssertEqual(s.total, ProcessInfo.processInfo.physicalMemory)
        XCTAssertGreaterThan(s.used, 0)
        XCTAssertLessThanOrEqual(s.used, s.total)
        XCTAssertTrue((0...1).contains(s.usedFraction))
    }

    func testAudioProbeDoesNotFail() {
        // No assertion on content (depends on what's playing); it just must not crash.
        _ = AudioActivity.current()
    }
}
