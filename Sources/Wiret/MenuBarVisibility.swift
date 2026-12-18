import CoreGraphics
import Foundation

enum MenuBarVisibility {
    /// Returns true when the status item frame is placed in the visible right-hand status area.
    /// - itemFrame: status item window frame (screen coords)
    /// - rightArea: NSScreen.auxiliaryTopRightArea (nil on screens without a notch → always visible)
    /// - screenFrame: the screen's frame
    static func isItemVisible(itemFrame: CGRect, rightArea: CGRect?, screenFrame: CGRect) -> Bool {
        if itemFrame.isEmpty {
            return false
        }

        if let rightArea {
            return itemFrame.minX >= rightArea.minX && itemFrame.maxX <= rightArea.maxX
        }

        return itemFrame.minX >= screenFrame.minX && itemFrame.maxX <= screenFrame.maxX
    }
}

/// 옛 버전이 저장해 둔 상태 막대 아이콘 고정 자리를 걷어 낸다.
///
/// 0.0.20부터 옛 버전은 `NSStatusItem Preferred Position Item-0` 에 172를 써서 아이콘을 제어 센터 바로 옆,
/// 곧 시스템 아이콘 구역 안에 고정했다. macOS 26의 제어 센터는 그 구역에 놓인 앱 항목을 차단 목록에 넣어
/// 아이콘이 아예 그려지지 않는다. 그래서 옛 버전이 쓴 값(172)만 지우고, 자리는 macOS와 사용자의 ⌘ 드래그에 맡긴다.
/// 사용자가 ⌘ 드래그로 정한 다른 값이나 값이 없는 경우는 건드리지 않는다.
enum StatusItemPlacement {
    /// Wiret의 상태 막대 항목이 쓰는 고정 autosaveName.
    ///
    /// AppKit 기본 이름인 `Item-0` 항목이 macOS 26 제어 센터의 차단 목록에 올랐고, 시스템 설정의
    /// "메뉴 막대에서 허용" 스위치를 켜도 풀리지 않았다. 그래서 Wiret은 자기 이름을 정해 제어 센터가
    /// 새 항목으로 보게 한다. `Item-0` 아래 저장돼 있던 옛 자리는 이어받지 않는다.
    static let autosaveName = "WiretStatusItem"

    /// AppKit이 상태 막대 항목에 붙이던 옛 기본 autosaveName.
    ///
    /// 지금은 쓰지 않고, `removeLegacyPin` 이 옛 버전이 남긴 고정 값(172)을 지울 때만 쓴다.
    static let defaultAutosaveName = "Item-0"

    /// 옛 버전이 고정하려고 쓰던 값.
    static let legacyPinnedPosition: Double = 172

    static func preferredPositionKey(for autosaveName: String) -> String {
        "NSStatusItem Preferred Position \(autosaveName)"
    }

    /// 저장된 자리가 옛 고정 값(172)일 때만 지운다. 상태 막대 항목을 만들기 전에 부른다.
    static func removeLegacyPin(
        autosaveName: String = defaultAutosaveName,
        in defaults: UserDefaults
    ) {
        let key = preferredPositionKey(for: autosaveName)
        guard let stored = defaults.object(forKey: key) as? NSNumber,
              stored.doubleValue == legacyPinnedPosition else { return }
        defaults.removeObject(forKey: key)
    }
}

/// 아이콘이 숨었을 때 상태 막대 항목을 다시 만들지 정한다.
///
/// 다시 만들어도 메뉴 막대가 꽉 차 있으면 다시 숨는다. 그때마다 갈아끼우면
/// 아이콘이 깜빡이기만 하므로 일정 시간에 한 번만 시도한다. 남은 경우는 실행할 때의 안내 창과 Dock 아이콘이 맡는다.
enum StatusItemRecovery {
    static let minimumRecreateInterval: TimeInterval = 10 * 60

    static func shouldRecreate(
        isVisible: Bool,
        isMenuOpen: Bool,
        lastAttempt: Date?,
        now: Date,
        minimumInterval: TimeInterval = minimumRecreateInterval
    ) -> Bool {
        if isVisible { return false }
        // 열린 메뉴의 항목을 치우면 사용자가 보던 메뉴가 갑자기 닫힌다.
        if isMenuOpen { return false }
        guard let lastAttempt else { return true }
        return now.timeIntervalSince(lastAttempt) >= minimumInterval
    }
}
