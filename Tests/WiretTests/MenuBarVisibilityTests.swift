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

    private let key = "NSStatusItem Preferred Position Item-0"

    /// 옛 버전이 쓴 172는 아이콘이 사라지게 하므로 지운다.
    func testRemoveLegacyPinRemovesPinnedValue() {
        defaults.set(172, forKey: key)

        StatusItemPlacement.removeLegacyPin(in: defaults)

        XCTAssertNil(defaults.object(forKey: key))
    }

    /// 사용자가 ⌘ 드래그로 정한 자리는 지키지 않으면 안 된다.
    func testRemoveLegacyPinKeepsOtherValue() {
        defaults.set(900, forKey: key)

        StatusItemPlacement.removeLegacyPin(in: defaults)

        XCTAssertEqual(defaults.double(forKey: key), 900)
    }

    func testAutosaveNameIsFixedAndDiffersFromDefault() {
        XCTAssertEqual(StatusItemPlacement.autosaveName, "WiretStatusItem")
        XCTAssertNotEqual(StatusItemPlacement.autosaveName, StatusItemPlacement.defaultAutosaveName)
    }

    func testRemoveLegacyPinIsNoOpWhenKeyMissing() {
        StatusItemPlacement.removeLegacyPin(in: defaults)

        XCTAssertNil(defaults.object(forKey: key))
    }

    func testRemoveLegacyPinRespectsCustomAutosaveName() {
        defaults.set(172, forKey: "NSStatusItem Preferred Position Wiret")
        defaults.set(172, forKey: key)

        StatusItemPlacement.removeLegacyPin(autosaveName: "Wiret", in: defaults)

        XCTAssertNil(defaults.object(forKey: "NSStatusItem Preferred Position Wiret"))
        XCTAssertEqual(defaults.double(forKey: key), 172)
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
