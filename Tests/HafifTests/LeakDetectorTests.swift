import XCTest
@testable import Hafif

final class LeakDetectorTests: XCTestCase {
    let MB: UInt64 = 1_048_576

    /// Samples every 30 s, like the app does.
    private func series(count: Int, start: UInt64, perStep: Int64, noise: (Int) -> Int64 = { _ in 0 })
        -> [(t: TimeInterval, bytes: UInt64)] {
        (0..<count).map { i in
            let v = Int64(start) + perStep * Int64(i) + noise(i)
            return (t: Double(i) * 30, bytes: UInt64(max(0, v)))
        }
    }

    func testSteadyGrowthIsALeak() {
        // 41 points = 20 min, +20 MB each step = +800 MB
        let pts = series(count: 41, start: 1000 * MB, perStep: Int64(20 * MB))
        let f = LeakDetector.analyze(pts, now: pts.last!.t)
        XCTAssertEqual(f?.minutes, 20)
        XCTAssertEqual(f?.grew, 800 * MB)
    }

    func testGrowthWithSmallNoiseIsStillALeak() {
        let pts = series(count: 60, start: 500 * MB, perStep: Int64(15 * MB),
                         noise: { i in (i % 2 == 0 ? 1 : -1) * Int64(20 * MB) })
        XCTAssertNotNil(LeakDetector.analyze(pts, now: pts.last!.t))
    }

    func testFlatUsageIsNotALeak() {
        let pts = series(count: 60, start: 2000 * MB, perStep: 0, noise: { i in Int64(i % 5) * Int64(50 * MB) })
        XCTAssertNil(LeakDetector.analyze(pts, now: pts.last!.t))
    }

    func testSmallGrowthIsIgnored() {
        // +5 MB per step over 20 min = +200 MB < 500 MB threshold
        let pts = series(count: 41, start: 1000 * MB, perStep: Int64(5 * MB))
        XCTAssertNil(LeakDetector.analyze(pts, now: pts.last!.t))
    }

    func testTooShortWindowIsIgnored() {
        // 30 points but only 10 minutes (every 20 s)
        let pts = (0..<30).map { i in (t: Double(i) * 20, bytes: 1000 * MB + UInt64(i) * 50 * MB) }
        XCTAssertNil(LeakDetector.analyze(pts, now: pts.last!.t))
    }

    func testTooFewPointsIsIgnored() {
        let pts = series(count: 10, start: 1000 * MB, perStep: Int64(200 * MB))
        XCTAssertNil(LeakDetector.analyze(pts, now: 3000))
    }

    func testSingleJumpIsNotALeak() {
        // Flat, then one big jump (e.g. opening a large file): growth is real but not a steady trend.
        let pts = (0..<60).map { i in (t: Double(i) * 30, bytes: (i < 55 ? 1000 : 2000) * MB) }
        XCTAssertNil(LeakDetector.analyze(pts, now: pts.last!.t))
    }

    func testShrinkingIsNotALeak() {
        let pts = series(count: 60, start: 3000 * MB, perStep: -Int64(20 * MB))
        XCTAssertNil(LeakDetector.analyze(pts, now: pts.last!.t))
    }
}
