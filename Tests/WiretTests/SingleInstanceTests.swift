import XCTest
@testable import Wiret

final class SingleInstanceTests: XCTestCase {
    private let own = "/Applications/Wiret.app"

    private func decide(_ others: [RunningInstance], ownPID: pid_t = 1000, ownPath: String? = nil) -> SingleInstanceDecision {
        SingleInstance.decide(ownPID: ownPID, ownBundlePath: ownPath ?? own, others: others)
    }

    func testNoOthersProceeds() {
        XCTAssertEqual(decide([]), .proceed)
    }

    func testOnlyOwnPIDProceeds() {
        let me = RunningInstance(pid: 1000, bundlePath: own, isTerminated: false)
        XCTAssertEqual(decide([me]), .proceed)
    }

    func testTerminatedOtherProceeds() {
        let dead = RunningInstance(pid: 200, bundlePath: "/tmp/Wiret.app", isTerminated: true)
        XCTAssertEqual(decide([dead]), .proceed)
    }

    func testSamePathActivatesExisting() {
        let other = RunningInstance(pid: 200, bundlePath: own, isTerminated: false)
        XCTAssertEqual(decide([other]), .activateExistingAndExit(200))
    }

    func testSamePathVariantsAreEqual() {
        for variant in ["/Applications/Wiret.app/", "/Applications/./Wiret.app", "/Applications/Foo/../Wiret.app"] {
            let other = RunningInstance(pid: 200, bundlePath: variant, isTerminated: false)
            XCTAssertEqual(decide([other]), .activateExistingAndExit(200), variant)
        }
        let other = RunningInstance(pid: 200, bundlePath: own, isTerminated: false)
        XCTAssertEqual(decide([other], ownPath: "/Applications/Wiret.app/"), .activateExistingAndExit(200))
    }

    func testDifferentPathAsksToReplace() {
        let other = RunningInstance(pid: 200, bundlePath: "/Users/x/build/Wiret.app", isTerminated: false)
        XCTAssertEqual(decide([other]), .askToReplace(existing: 200, existingPath: "/Users/x/build/Wiret.app"))
    }

    func testUnknownPathAsksToReplace() {
        let other = RunningInstance(pid: 200, bundlePath: nil, isTerminated: false)
        XCTAssertEqual(decide([other]), .askToReplace(existing: 200, existingPath: nil))
    }

    func testFirstDifferentPathIsChosen() {
        let a = RunningInstance(pid: 200, bundlePath: "/a/Wiret.app", isTerminated: false)
        let b = RunningInstance(pid: 300, bundlePath: "/b/Wiret.app", isTerminated: false)
        XCTAssertEqual(decide([a, b]), .askToReplace(existing: 200, existingPath: "/a/Wiret.app"))
    }

    func testSamePathWinsOverDifferentPath() {
        let different = RunningInstance(pid: 200, bundlePath: "/Users/x/build/Wiret.app", isTerminated: false)
        let same = RunningInstance(pid: 300, bundlePath: own, isTerminated: false)
        XCTAssertEqual(decide([different, same]), .activateExistingAndExit(300))
        XCTAssertEqual(decide([same, different]), .activateExistingAndExit(300))
    }

    func testSamePathWithHigherPIDProceeds() {
        let newer = RunningInstance(pid: 2000, bundlePath: own, isTerminated: false)
        XCTAssertEqual(decide([newer]), .proceed)
    }

    func testDifferentPathWithHigherPIDProceeds() {
        let newer = RunningInstance(pid: 2000, bundlePath: "/Users/x/build/Wiret.app", isTerminated: false)
        XCTAssertEqual(decide([newer]), .proceed)
    }

    func testOnlyLowerPIDCountsInMixture() {
        let newerSame = RunningInstance(pid: 2000, bundlePath: own, isTerminated: false)
        let olderDifferent = RunningInstance(pid: 200, bundlePath: "/b/Wiret.app", isTerminated: false)
        XCTAssertEqual(decide([newerSame, olderDifferent]), .askToReplace(existing: 200, existingPath: "/b/Wiret.app"))
    }

    func testRelaunchArgumentsWaitForPIDAndPassValuesAsArguments() {
        let path = "/Applications/My \"Wiret\" $HOME.app"
        let args = SingleInstance.relaunchArguments(bundlePath: path, pid: 4242)
        XCTAssertEqual(args.first, "-c")
        XCTAssertTrue(args[1].contains("kill -0 \"$1\""))
        XCTAssertTrue(args[1].contains("open \"$0\""))
        XCTAssertFalse(args[1].contains(path))
        XCTAssertFalse(args[1].contains("4242"))
        XCTAssertEqual(Array(args.suffix(2)), [path, "4242"])
    }
}
