import XCTest
@testable import Wiret

final class TodayScheduleTests: XCTestCase {
    /// 시간대를 고정하지 않으면 실행 지역에 따라 같은 시각이 다른 날이 된다.
    /// (UTC 러너에서 한국 기준 정오가 전날로 넘어가 테스트가 깨진 적이 있다.)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    /// 하루 한가운데라, 몇 시간을 더하고 빼도 같은 날 안에 머문다.
    private lazy var noon = calendar.date(
        from: DateComponents(year: 2026, month: 9, day: 16, hour: 12)
    )!

    private func meeting(id: String, offsetHours: Double, durationMinutes: Double = 60) -> Meeting {
        let start = noon.addingTimeInterval(offsetHours * 3600)
        return Meeting(id: id, title: id, start: start, end: start.addingTimeInterval(durationMinutes * 60))
    }

    func testKeepsOnlyMeetingsStartingToday() {
        let today = meeting(id: "today", offsetHours: 1)
        let tomorrow = meeting(id: "tomorrow", offsetHours: 30)
        let yesterday = meeting(id: "yesterday", offsetHours: -30)

        let result = TodaySchedule.meetings(in: [tomorrow, today, yesterday], on: noon, calendar: calendar)

        XCTAssertEqual(result, [today])
    }

    func testSortsByStartTime() {
        let later = meeting(id: "later", offsetHours: 3)
        let earlier = meeting(id: "earlier", offsetHours: 1)

        let result = TodaySchedule.meetings(in: [later, earlier], on: noon, calendar: calendar)

        XCTAssertEqual(result.map(\.id), ["earlier", "later"])
    }

    /// 같은 시각에 시작하면 먼저 끝나는 회의를 위에 둔다. 순서가 흔들리면 체크박스도 흔들린다.
    func testSameStartIsOrderedByEnd() {
        let long = meeting(id: "long", offsetHours: 1, durationMinutes: 120)
        let short = meeting(id: "short", offsetHours: 1, durationMinutes: 30)

        let result = TodaySchedule.meetings(in: [long, short], on: noon, calendar: calendar)

        XCTAssertEqual(result.map(\.id), ["short", "long"])
    }

    func testEmptyWhenNothingToday() {
        let tomorrow = meeting(id: "tomorrow", offsetHours: 30)

        XCTAssertTrue(TodaySchedule.meetings(in: [tomorrow], on: noon, calendar: calendar).isEmpty)
    }
}

final class MeetingExclusionStoreTests: XCTestCase {
    private let suiteName = "MeetingExclusionStoreTests"
    private var defaults: UserDefaults!
    private var store: MeetingExclusionStore!
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
        store = MeetingExclusionStore(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        store = nil
        super.tearDown()
    }

    private func meeting(
        id: String,
        title: String? = nil,
        startOffset: TimeInterval = 0,
        duration: TimeInterval = 3600
    ) -> Meeting {
        let start = now.addingTimeInterval(startOffset)
        return Meeting(id: id, title: title ?? id, start: start, end: start.addingTimeInterval(duration))
    }

    /// 기본은 모두 포함이다. 새 회의가 생겨도 손대지 않아야 녹음된다.
    func testNothingIsExcludedByDefault() {
        XCTAssertFalse(store.isExcluded(meeting(id: "m1")))
        XCTAssertTrue(store.excludedIDs.isEmpty)
    }

    func testExcludingAndIncludingAgain() {
        let m = meeting(id: "m1")

        store.setExcluded(true, meeting: m)
        XCTAssertTrue(store.isExcluded(m))
        XCTAssertEqual(store.excludedIDs, ["m1"])

        store.setExcluded(false, meeting: m)
        XCTAssertFalse(store.isExcluded(m))
        XCTAssertTrue(store.excludedIDs.isEmpty)
    }

    func testExclusionSurvivesANewStoreOnTheSameDefaults() {
        store.setExcluded(true, meeting: meeting(id: "m1"))

        let reopened = MeetingExclusionStore(defaults: defaults)

        XCTAssertEqual(reopened.excludedIDs, ["m1"])
    }

    // MARK: - 기본으로 빠지는 "바쁨" 일정

    /// Google 캘린더의 자리 표시 일정은 한국어 환경에서 "바쁨", 영어 환경에서 "Busy"로 보인다.
    func testDefaultRuleMatchesBusyPlaceholderTitles() {
        for title in ["바쁨", " 바쁨 ", "Busy", "busy", "BUSY\n"] {
            XCTAssertTrue(
                MeetingExclusionStore.isExcludedByDefault(meeting(id: "m", title: title)),
                "\(title.debugDescription)는 기본으로 빠져야 합니다"
            )
        }
    }

    /// 제목에 "바쁨"이 들어갔을 뿐인 회의는 실제 회의라 그대로 둔다.
    func testDefaultRuleLeavesOrdinaryMeetingsAlone() {
        for title in ["주간 회의", "바쁨 해소 회의", "Busy season review", ""] {
            XCTAssertFalse(
                MeetingExclusionStore.isExcludedByDefault(meeting(id: "m", title: title)),
                "\(title.debugDescription)는 기본으로 포함돼야 합니다"
            )
        }
    }

    /// 손대지 않은 "바쁨" 일정은 빠지지만, 기본값이라 따로 저장하지 않는다.
    func testBusyMeetingIsExcludedByDefaultWithoutStoringIt() {
        XCTAssertTrue(store.isExcluded(meeting(id: "b1", title: "바쁨")))
        XCTAssertTrue(store.excludedIDs.isEmpty)
        XCTAssertTrue(store.includedIDs.isEmpty)
    }

    /// 켠 "바쁨" 일정은 앱을 다시 켜도 켜진 채여야 하고, 다시 끄면 기본값이라 기록이 사라진다.
    func testIncludingBusyMeetingPersistsAndTurningItOffRemovesTheOverride() {
        let busy = meeting(id: "b1", title: "바쁨")

        store.setExcluded(false, meeting: busy)

        let reopened = MeetingExclusionStore(defaults: defaults)
        XCTAssertFalse(reopened.isExcluded(busy))
        XCTAssertEqual(reopened.includedIDs, ["b1"])
        XCTAssertTrue(reopened.excludedIDs.isEmpty)

        reopened.setExcluded(true, meeting: busy)

        XCTAssertTrue(reopened.isExcluded(busy))
        XCTAssertTrue(reopened.includedIDs.isEmpty)
        XCTAssertTrue(reopened.excludedIDs.isEmpty)
    }

    // MARK: - 기본으로 빠지는 휴가와 긴 일정

    func testDefaultRuleMatchesVacationTitle() {
        for title in ["휴가", " 휴가 ", "휴가\n"] {
            XCTAssertTrue(
                MeetingExclusionStore.isExcludedByDefault(meeting(id: "m", title: title)),
                "\(title.debugDescription)는 기본으로 빠져야 합니다"
            )
        }
    }

    /// 제목에 "휴가"가 들어갔을 뿐인 회의는 실제 회의라 그대로 둔다.
    func testDefaultRuleLeavesMeetingsMentioningVacationAlone() {
        for title in ["휴가 정책 논의", "휴가자 업무 인계"] {
            XCTAssertFalse(
                MeetingExclusionStore.isExcludedByDefault(meeting(id: "m", title: title)),
                "\(title.debugDescription)는 기본으로 포함돼야 합니다"
            )
        }
    }

    func testDefaultRuleExcludesMeetingsOfFourHoursOrMore() {
        for duration: TimeInterval in [4 * 3600, 8 * 3600, 24 * 3600] {
            XCTAssertTrue(
                MeetingExclusionStore.isExcludedByDefault(meeting(id: "m", title: "워크숍", duration: duration)),
                "\(duration)초 일정은 기본으로 빠져야 합니다"
            )
        }
    }

    func testDefaultRuleKeepsMeetingsShorterThanFourHours() {
        let m = meeting(id: "m", title: "워크숍", duration: 3 * 3600 + 59 * 60)

        XCTAssertFalse(MeetingExclusionStore.isExcludedByDefault(m))
    }

    /// 휴가와 긴 일정도 사용자가 켜면 켜진 채 남고, 다시 끄면 기본값이라 기록이 사라진다.
    func testIncludingVacationAndLongMeetingPersistsAndTurningItOffRemovesTheOverride() {
        let vacation = meeting(id: "v1", title: "휴가")
        let long = meeting(id: "l1", title: "워크숍", duration: 4 * 3600)

        for m in [vacation, long] {
            XCTAssertTrue(store.isExcluded(m))
            store.setExcluded(false, meeting: m)
        }

        let reopened = MeetingExclusionStore(defaults: defaults)
        XCTAssertFalse(reopened.isExcluded(vacation))
        XCTAssertFalse(reopened.isExcluded(long))
        XCTAssertEqual(reopened.includedIDs, ["v1", "l1"])

        reopened.setExcluded(true, meeting: vacation)
        reopened.setExcluded(true, meeting: long)

        XCTAssertTrue(reopened.isExcluded(vacation))
        XCTAssertTrue(reopened.isExcluded(long))
        XCTAssertTrue(reopened.includedIDs.isEmpty)
        XCTAssertTrue(reopened.excludedIDs.isEmpty)
    }

    // MARK: - 녹음을 시작한 회의는 계속 포함

    /// 녹음 중에 캘린더에서 4시간 이상으로 늘려도 빠지면 안 된다. 앱을 다시 켜도 마찬가지다.
    func testKeptMeetingStaysIncludedAfterItIsExtended() {
        let extended = meeting(id: "m1", duration: 5 * 3600)
        XCTAssertTrue(store.isExcluded(extended))

        store.keepIncluded(meeting(id: "m1", duration: 3 * 3600))

        XCTAssertFalse(store.isExcluded(extended))
        XCTAssertFalse(MeetingExclusionStore(defaults: defaults).isExcluded(extended))
    }

    func testTurningOffAKeptMeetingStillExcludesIt() {
        store.keepIncluded(meeting(id: "m1", duration: 3 * 3600))
        let extended = meeting(id: "m1", duration: 5 * 3600)

        store.setExcluded(true, meeting: extended)

        XCTAssertTrue(store.isExcluded(extended))
        XCTAssertTrue(store.includedIDs.isEmpty)
    }

    func testKeepIncludedDoesNotOverrideExclusions() {
        let userExcluded = meeting(id: "m1")
        store.setExcluded(true, meeting: userExcluded)
        let defaultExcluded = meeting(id: "l1", duration: 4 * 3600)

        store.keepIncluded(userExcluded)
        store.keepIncluded(defaultExcluded)

        XCTAssertTrue(store.isExcluded(userExcluded))
        XCTAssertTrue(store.isExcluded(defaultExcluded))
        XCTAssertTrue(store.includedIDs.isEmpty)
    }

    func testPruneDropsOldKeptMeetings() {
        store.keepIncluded(meeting(id: "old", startOffset: -5 * 24 * 3600))
        store.keepIncluded(meeting(id: "today"))

        store.prune(now: now)

        XCTAssertEqual(store.includedIDs, ["today"])
    }

    /// 일반 회의를 다시 켜면 기본값이라 켠 기록도 남기지 않는다.
    func testIncludingOrdinaryMeetingAgainStoresNothing() {
        let m = meeting(id: "m1", title: "주간 회의")
        store.setExcluded(true, meeting: m)

        store.setExcluded(false, meeting: m)

        XCTAssertFalse(store.isExcluded(m))
        XCTAssertTrue(store.excludedIDs.isEmpty)
        XCTAssertTrue(store.includedIDs.isEmpty)
    }

    /// 켠 기록도 반복 일정마다 쌓이므로 뺀 기록과 같이 정리돼야 한다.
    func testPruneCleansBothExcludedAndIncludedRecords() {
        store.setExcluded(true, meeting: meeting(id: "old-excluded", startOffset: -5 * 24 * 3600))
        store.setExcluded(false, meeting: meeting(id: "old-busy", title: "바쁨", startOffset: -5 * 24 * 3600))
        store.setExcluded(true, meeting: meeting(id: "today-excluded"))
        store.setExcluded(false, meeting: meeting(id: "today-busy", title: "바쁨"))

        store.prune(now: now)

        XCTAssertEqual(store.excludedIDs, ["today-excluded"])
        XCTAssertEqual(store.includedIDs, ["today-busy"])
    }

    /// 반복 일정은 회차마다 식별자가 달라 기록이 계속 쌓인다.
    func testPruneDropsOldExclusions() {
        store.setExcluded(true, meeting: meeting(id: "old", startOffset: -5 * 24 * 3600))
        store.setExcluded(true, meeting: meeting(id: "today", startOffset: 0))

        store.prune(now: now)

        XCTAssertEqual(store.excludedIDs, ["today"])
    }

    /// 시계가 조금 어긋나도 오늘 뺀 회의가 지워지면 안 된다.
    func testPruneKeepsRecentExclusions() {
        store.setExcluded(true, meeting: meeting(id: "yesterday", startOffset: -20 * 3600))

        store.prune(now: now)

        XCTAssertEqual(store.excludedIDs, ["yesterday"])
    }
}
