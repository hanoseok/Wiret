import Foundation

/// 오늘의 일정 메뉴에 보여줄 회의를 고르는 규칙.
enum TodaySchedule {
    /// `date`와 같은 날에 시작하는 회의를 시작 시각 순으로 돌려준다.
    static func meetings(
        in meetings: [Meeting],
        on date: Date,
        calendar: Calendar = .current
    ) -> [Meeting] {
        meetings
            .filter { calendar.isDate($0.start, inSameDayAs: date) }
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                return lhs.end < rhs.end
            }
    }
}

/// 자동 녹음·알림에서 뺄 회의를 정하고, 사용자가 바꾼 것을 기억한다.
///
/// 기본값은 "모두 포함"이고, "바쁨"·"휴가" 일정과 4시간 이상인 일정만 기본으로 빠진다(`isExcludedByDefault`).
/// 기본값과 다르게 고른 것과 녹음을 시작한 회의(`keepIncluded`)만 저장하므로, 새로 생긴 회의는 따로 손대지
/// 않아도 기본 규칙을 따른다.
/// 기본 규칙으로 빠지는 회의는 저장하지 않으므로 식별자 목록만으로는 제외 여부를 알 수 없다.
/// 제외 여부는 항상 `isExcluded(_:)`로 묻는다.
///
/// 회의 식별자에는 시작 시각이 섞여 있어 같은 반복 일정이라도 회차마다 다르다. 그대로 두면
/// 기록이 무한히 쌓이므로 시작 시각을 함께 저장해 지난 것은 지운다.
final class MeetingExclusionStore {
    /// 사용자가 직접 뺀 회의.
    private static let excludedKey = "excludedMeetingIDs"
    /// 기본으로 빠지는 회의를 사용자가 다시 켠 것과 녹음을 시작해 계속 포함할 회의.
    private static let includedKey = "includedMeetingIDs"
    /// 지난 회의 기록을 얼마나 남겨 둘지. 시계가 조금 어긋나도 오늘 것이 지워지지 않을 만큼 넉넉히 둔다.
    private static let retention: TimeInterval = 2 * 24 * 3600
    /// 이 길이 이상인 일정은 기본으로 빠진다.
    private static let longMeetingDuration: TimeInterval = 4 * 3600

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// 사용자가 손대지 않았을 때 빠지는 회의인지.
    ///
    /// - 제목이 "바쁨"(영어 환경은 "Busy"): Google 캘린더가 다른 캘린더의 일정을 내용 없이 보여 주는
    ///   자리 표시 일정이다. 실제 회의인지 알 수 없어 녹음하거나 알릴 이유가 없다.
    /// - 제목이 "휴가"이거나 4시간 이상인 일정: 회의실 예약, 약속, 휴가처럼 시간을 막아 둔 일정이라
    ///   녹음할 회의가 아니다.
    static func isExcludedByDefault(_ meeting: Meeting) -> Bool {
        let title = meeting.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title == "바쁨" || title.caseInsensitiveCompare("Busy") == .orderedSame
            || title == "휴가"
            || meeting.end.timeIntervalSince(meeting.start) >= longMeetingDuration
    }

    /// 회의 식별자 → 회의 시작 시각(epoch).
    private func overrides(forKey key: String) -> [String: Double] {
        defaults.dictionary(forKey: key) as? [String: Double] ?? [:]
    }

    /// 사용자가 직접 뺀 회의. 기본 규칙으로 빠지는 회의는 들어 있지 않다.
    var excludedIDs: Set<String> {
        Set(overrides(forKey: Self.excludedKey).keys)
    }

    /// 기본 규칙과 상관없이 포함하는 회의. 사용자가 다시 켰거나 녹음을 시작한 회의다.
    var includedIDs: Set<String> {
        Set(overrides(forKey: Self.includedKey).keys)
    }

    func isExcluded(_ meeting: Meeting) -> Bool {
        if overrides(forKey: Self.includedKey)[meeting.id] != nil { return false }
        if overrides(forKey: Self.excludedKey)[meeting.id] != nil { return true }
        return Self.isExcludedByDefault(meeting)
    }

    /// 기본값과 같아지면 기록을 지운다. 남겨 두면 나중에 기본 규칙이 바뀌어도 이 회의만 예전 값에 묶인다.
    func setExcluded(_ excluded: Bool, meeting: Meeting) {
        var excludedOverrides = overrides(forKey: Self.excludedKey)
        var includedOverrides = overrides(forKey: Self.includedKey)
        excludedOverrides.removeValue(forKey: meeting.id)
        includedOverrides.removeValue(forKey: meeting.id)
        if excluded != Self.isExcludedByDefault(meeting) {
            let start = meeting.start.timeIntervalSince1970
            if excluded {
                excludedOverrides[meeting.id] = start
            } else {
                includedOverrides[meeting.id] = start
            }
        }
        defaults.set(excludedOverrides, forKey: Self.excludedKey)
        defaults.set(includedOverrides, forKey: Self.includedKey)
    }

    /// 녹음을 시작한 회의를 계속 포함으로 고정한다.
    ///
    /// 녹음 중에 캘린더에서 길이가 4시간 이상으로 늘거나 제목이 "휴가"로 바뀌면 기본 규칙으로 빠져 녹음이
    /// 중간에 끊긴다. 그래서 지금은 기본값과 같아도 켠 기록으로 남긴다. 이미 빠진 회의는 건드리지 않고,
    /// 사용자가 체크를 끄면 `setExcluded`가 이 기록을 지우므로 끄는 선택이 언제나 이긴다.
    func keepIncluded(_ meeting: Meeting) {
        guard !isExcluded(meeting) else { return }
        var includedOverrides = overrides(forKey: Self.includedKey)
        includedOverrides[meeting.id] = meeting.start.timeIntervalSince1970
        defaults.set(includedOverrides, forKey: Self.includedKey)
    }

    /// 보관 기간이 지난 기록을 지운다.
    func prune(now: Date = Date()) {
        let cutoff = now.addingTimeInterval(-Self.retention).timeIntervalSince1970
        for key in [Self.excludedKey, Self.includedKey] {
            let current = overrides(forKey: key)
            let kept = current.filter { $0.value >= cutoff }
            if kept.count != current.count {
                defaults.set(kept, forKey: key)
            }
        }
    }
}
