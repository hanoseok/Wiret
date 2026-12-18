import XCTest
@testable import Wiret

final class MenuBarVisibilityTests: XCTestCase {
    private let screenFrame = CGRect(x: 0, y: 0, width: 1800, height: 1169)
    private let rightArea = CGRect(x: 1010, y: 1131, width: 790, height: 38)

    func testHiddenOverflow() {
        let itemFrame = CGRect(x: 606, y: 1130, width: 30, height: 39)
        XCTAssertFalse(MenuBarVisibility.isItemVisible(itemFrame: itemFrame, rightArea: rightArea, screenFrame: screenFrame))
    }

    func testVisibleInRightArea() {
        let itemFrame = CGRect(x: 1040, y: 1130, width: 30, height: 39)
        XCTAssertTrue(MenuBarVisibility.isItemVisible(itemFrame: itemFrame, rightArea: rightArea, screenFrame: screenFrame))
    }

    func testNoNotchAlwaysVisibleWhenInsideScreen() {
        let itemFrame = CGRect(x: 606, y: 1130, width: 30, height: 39)
        XCTAssertTrue(MenuBarVisibility.isItemVisible(itemFrame: itemFrame, rightArea: nil, screenFrame: screenFrame))
    }

    func testEmptyFrameIsNeverVisible() {
        let itemFrame = CGRect.zero
        XCTAssertFalse(MenuBarVisibility.isItemVisible(itemFrame: itemFrame, rightArea: rightArea, screenFrame: screenFrame))
    }
}

final class StatusItemPlacementTests: XCTestCase {
    private let suiteName = "WiretStatusItemPlacementTests"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    /// AppKit이 읽는 키 이름과 정확히 같아야 자리가 적용된다.
    func testPinWritesPreferredPositionForDefaultAutosaveName() {
        StatusItemPlacement.pin(in: defaults)

        XCTAssertEqual(defaults.double(forKey: "NSStatusItem Preferred Position Item-0"), 172)
    }

    /// 사용자가 옮겨 저장된 자리(노치 뒤로 숨던 276)도 덮어쓴다.
    func testPinOverwritesStoredPosition() {
        defaults.set(276, forKey: "NSStatusItem Preferred Position Item-0")

        StatusItemPlacement.pin(in: defaults)

        XCTAssertEqual(defaults.double(forKey: "NSStatusItem Preferred Position Item-0"), 172)
    }

    func testPinUsesGivenAutosaveName() {
        StatusItemPlacement.pin(autosaveName: "Wiret", position: 180, in: defaults)

        XCTAssertEqual(defaults.double(forKey: "NSStatusItem Preferred Position Wiret"), 180)
        XCTAssertNil(defaults.object(forKey: "NSStatusItem Preferred Position Item-0"))
    }

    /// 제어 센터(약 161)와 Spotlight(183) 사이여야 제어 센터 바로 왼쪽에 놓인다.
    func testPinnedPositionSitsBetweenControlCenterAndSpotlight() {
        XCTAssertGreaterThan(StatusItemPlacement.pinnedStatusItemPosition, 161)
        XCTAssertLessThan(StatusItemPlacement.pinnedStatusItemPosition, 183)
    }
}

final class StatusItemRecoveryTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testVisibleItemIsLeftAlone() {
        XCTAssertFalse(StatusItemRecovery.shouldRecreate(isVisible: true, isMenuOpen: false, lastAttempt: nil, now: now))
    }

    func testHiddenItemIsRecreatedOnFirstAttempt() {
        XCTAssertTrue(StatusItemRecovery.shouldRecreate(isVisible: false, isMenuOpen: false, lastAttempt: nil, now: now))
    }

    func testHiddenItemIsNotRecreatedWhileMenuIsOpen() {
        XCTAssertFalse(StatusItemRecovery.shouldRecreate(isVisible: false, isMenuOpen: true, lastAttempt: nil, now: now))
    }

    /// 다시 만들어도 숨는 경우 매분 갈아끼우며 깜빡이지 않도록 한다.
    func testHiddenItemIsNotRecreatedAgainWithinInterval() {
        let lastAttempt = now.addingTimeInterval(-(StatusItemRecovery.minimumRecreateInterval - 1))

        XCTAssertFalse(StatusItemRecovery.shouldRecreate(isVisible: false, isMenuOpen: false, lastAttempt: lastAttempt, now: now))
    }

    func testHiddenItemIsRecreatedAgainAfterInterval() {
        let lastAttempt = now.addingTimeInterval(-StatusItemRecovery.minimumRecreateInterval)

        XCTAssertTrue(StatusItemRecovery.shouldRecreate(isVisible: false, isMenuOpen: false, lastAttempt: lastAttempt, now: now))
    }
}
