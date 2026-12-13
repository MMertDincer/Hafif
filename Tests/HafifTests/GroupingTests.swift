import XCTest
@testable import Hafif

final class GroupingTests: XCTestCase {
    let chrome: pid_t = 100
    let safari: pid_t = 200
    lazy var apps: Set<pid_t> = [chrome, safari]
    let bundles: [(prefix: String, pid: pid_t)] = [
        ("/Applications/Google Chrome.app/", 100),
        ("/Applications/Safari.app/", 200),
    ]

    private func owner(pid: pid_t, responsible: pid_t? = nil, ppid: pid_t = 1, path: String = "/usr/bin/x",
                       parent: [pid_t: pid_t] = [:]) -> pid_t? {
        Grouping.owner(pid: pid, responsible: responsible ?? pid, ppid: ppid, path: path,
                       appPids: apps, parent: parent, bundlePaths: bundles)
    }

    func testAppMainProcessOwnsItself() {
        XCTAssertEqual(owner(pid: chrome), chrome)
    }

    func testResponsiblePidWins() {
        // Safari's WebContent: launched by launchd (ppid 1), lives in WebKit.framework, responsible = Safari.
        XCTAssertEqual(owner(pid: 900, responsible: safari, ppid: 1,
                             path: "/System/Library/Frameworks/WebKit.framework/XPCServices/WebContent"), safari)
    }

    func testWalksUpParentChain() {
        // 902 -> 901 -> Chrome
        XCTAssertEqual(owner(pid: 902, ppid: 901, parent: [901: chrome, 902: 901]), chrome)
    }

    func testFallsBackToBundlePath() {
        XCTAssertEqual(owner(pid: 903, ppid: 1,
                             path: "/Applications/Google Chrome.app/Contents/Frameworks/Helper.app/Contents/MacOS/Helper"), chrome)
    }

    func testSimilarlyNamedBundleIsNotMatched() {
        // "Google Chrome.app" must not swallow "Google Chrome Canary.app"
        XCTAssertNil(owner(pid: 904, ppid: 1, path: "/Applications/Google Chrome Canary.app/Contents/MacOS/x"))
    }

    func testUnrelatedDaemonHasNoOwner() {
        XCTAssertNil(owner(pid: 905, ppid: 1, path: "/usr/libexec/someDaemon"))
    }

    func testParentCycleTerminates() {
        XCTAssertNil(owner(pid: 906, ppid: 907, parent: [906: 907, 907: 906]))
    }
}

final class BackgroundNameTests: XCTestCase {
    func testHelperInsideAppBundleUsesAppName() {
        XCTAssertEqual(Grouping.backgroundName(path: "/Applications/Cursor.app/Contents/Frameworks/Cursor Helper (Renderer).app/Contents/MacOS/Cursor Helper (Renderer)"), "Cursor")
    }
    func testPlainDaemonUsesExecutableName() {
        XCTAssertEqual(Grouping.backgroundName(path: "/usr/libexec/remoting_me2me_host"), "remoting_me2me_host")
    }
    func testEmptyPath() {
        XCTAssertEqual(Grouping.backgroundName(path: ""), "?")
    }
}
