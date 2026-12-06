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

/// 상태 막대 아이콘을 메뉴 막대 오른쪽 끝(제어 센터 바로 왼쪽)에 고정한다.
///
/// macOS는 메뉴 막대가 가득 차면 왼쪽 아이콘부터 노치 뒤로 숨긴다. AppKit은 아이콘 자리를 앱의 표준
/// 사용자 기본값에 `NSStatusItem Preferred Position <autosaveName>` 키로 저장하고, 상태 막대 항목을 만들 때
/// 그 값을 읽어 자리를 정한다. 값은 상태 막대 오른쪽 끝에서 잰 거리(포인트)라 작을수록 시계·제어 센터에
/// 가깝고 가장 늦게 숨는다. 그래서 항목을 만들기 직전에 이 값을 써 둔다.
enum StatusItemPlacement {
    /// AppKit이 앱의 첫 상태 막대 항목에 붙이는 기본 autosaveName.
    ///
    /// Wiret은 상태 막대 항목을 하나만 쓰므로 항상 이 이름이 붙고, 지웠다가 다시 만들어도 같은 이름을 다시 쓴다.
    /// 이름을 직접 정하지 않고 기본값을 따르는 것은 기존 사용자의 저장된 자리(이 키)를 그대로 덮어쓰기 위해서다.
    static let defaultAutosaveName = "Item-0"

    /// 고정할 자리. 제어 센터(약 151~161)와 Spotlight(183) 사이 값이라 제어 센터 바로 왼쪽에 놓인다.
    ///
    /// 시스템 아이콘보다 오른쪽으로 보낼 수는 없으므로, 그 바로 옆이 노치 뒤로 가장 늦게 숨는 자리다.
    static let pinnedStatusItemPosition: Double = 172

    static func preferredPositionKey(for autosaveName: String) -> String {
        "NSStatusItem Preferred Position \(autosaveName)"
    }

    /// 상태 막대 항목을 만들기 전에 불러야 AppKit이 이 자리에 놓는다.
    static func pin(
        autosaveName: String = defaultAutosaveName,
        position: Double = pinnedStatusItemPosition,
        in defaults: UserDefaults
    ) {
        defaults.set(position, forKey: preferredPositionKey(for: autosaveName))
    }
}

/// 아이콘이 숨었을 때 상태 막대 항목을 다시 만들지 정한다.
///
/// 다시 만들면 고정한 자리에 새로 놓이지만, 메뉴 막대가 그래도 꽉 차 있으면 다시 숨는다. 그때마다 갈아끼우면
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
