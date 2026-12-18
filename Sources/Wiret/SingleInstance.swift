import AppKit

/// 같은 번들 ID로 실행 중인 다른 Wiret 프로세스의 정보.
struct RunningInstance: Equatable {
    let pid: pid_t
    let bundlePath: String?
    let isTerminated: Bool
}

enum SingleInstanceDecision: Equatable {
    /// 다른 인스턴스가 없으니 그대로 실행한다.
    case proceed
    /// 같은 위치의 앱이 이미 떠 있으니 그쪽을 앞으로 가져오고 이 프로세스는 끝낸다.
    case activateExistingAndExit(pid_t)
    /// 다른 위치의 앱이 떠 있으니 종료하고 이 앱을 실행할지 사용자에게 묻는다.
    case askToReplace(existing: pid_t, existingPath: String?)
}

/// 같은 번들 ID의 Wiret이 둘 이상 뜨면 설정(UserDefaults)을 공유해 회의를 두 번 자동 녹음할 수 있고,
/// 상태 막대 아이콘도 꼬이므로 한 번에 하나만 실행되게 한다.
enum SingleInstance {
    static let bundleIdentifier = "com.hanoseok.wiret"

    /// 판단 규칙 (순수 함수).
    /// - 자기 자신과 이미 종료된 인스턴스는 무시한다.
    /// - 나보다 먼저 뜬 인스턴스(pid가 더 작은 것)만 "기존 인스턴스"로 본다. 같은 경로의 사본 둘이
    ///   거의 동시에 실행되면 서로를 보고 둘 다 종료해 버리는 경합이 생기는데, pid는 대체로 실행 순서대로
    ///   커지므로 pid가 큰 쪽(나중에 뜬 쪽)만 양보하게 하면 동시에 떠도 하나는 남는다.
    ///   pid가 더 큰 인스턴스는 나중에 뜬 것이라 스스로 양보할 테니 무시하고 `proceed` 한다.
    /// - 같은 경로의 인스턴스가 하나라도 있으면 다른 경로의 인스턴스가 함께 있어도
    ///   `activateExistingAndExit`을 우선한다. 동일한 사본이 이미 떠 있다면 그걸 쓰는 게 가장 안전하다.
    /// - 같은 경로가 없으면 다른 경로의 첫 번째 인스턴스에 대해 `askToReplace`를 돌려준다.
    static func decide(ownPID: pid_t, ownBundlePath: String, others: [RunningInstance]) -> SingleInstanceDecision {
        let live = others.filter { $0.pid < ownPID && !$0.isTerminated }
        let ownPath = normalize(ownBundlePath)

        if let same = live.first(where: { $0.bundlePath.map(normalize) == ownPath }) {
            return .activateExistingAndExit(same.pid)
        }
        if let other = live.first {
            return .askToReplace(existing: other.pid, existingPath: other.bundlePath)
        }
        return .proceed
    }

    /// 끝의 `/`, `.`/`..`, 심볼릭 링크 차이로 같은 앱을 다른 앱으로 보지 않도록 경로를 정규화한다.
    static func normalize(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
    }

    // MARK: - 런타임

    /// `app.run()` 전에 호출한다. 번들 ID가 다르면(테스트, 직접 실행한 바이너리 등) 아무것도 하지 않는다.
    /// 이 프로세스를 계속 실행해도 되면 반환하고, 아니면 `exit(0)`으로 끝낸다.
    static func enforce() {
        guard Bundle.main.bundleIdentifier == bundleIdentifier else { return }

        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).map {
            RunningInstance(pid: $0.processIdentifier, bundlePath: $0.bundleURL?.path, isTerminated: $0.isTerminated)
        }
        let decision = decide(
            ownPID: ProcessInfo.processInfo.processIdentifier,
            ownBundlePath: Bundle.main.bundleURL.path,
            others: others
        )

        switch decision {
        case .proceed:
            return
        case .activateExistingAndExit(let pid):
            activate(pid)
            exit(0)
        case .askToReplace(let pid, let path):
            guard let existing = NSRunningApplication(processIdentifier: pid) else { return }
            if confirmReplace(existingPath: path) {
                if terminateAndWait(existing) { return }
                showCouldNotClose()
                exit(0)
            }
            activate(pid)
            exit(0)
        }
    }

    private static func activate(_ pid: pid_t) {
        NSRunningApplication(processIdentifier: pid)?.activate(options: [.activateIgnoringOtherApps])
    }

    /// 아직 앱이 시작 전이라 알림창을 띄우려면 활성화 정책을 먼저 정해 두어야 한다.
    private static func prepareForAlert() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    private static func confirmReplace(existingPath: String?) -> Bool {
        prepareForAlert()
        let alert = NSAlert()
        alert.messageText = "다른 위치의 Wiret이 이미 실행 중입니다"
        alert.informativeText = """
            실행 중인 Wiret: \(existingPath ?? "알 수 없음")
            지금 연 Wiret: \(Bundle.main.bundleURL.path)

            두 개를 함께 실행하면 같은 회의가 두 번 녹음될 수 있습니다.
            """
        alert.alertStyle = .warning
        alert.addButton(withTitle: "기존 Wiret 종료 후 실행")
        alert.addButton(withTitle: "취소")
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// 정상 종료를 요청해(녹음 중이던 파일이 저장되도록) 끝날 때까지 최대 `timeout`초 기다린다.
    private static func terminateAndWait(_ app: NSRunningApplication, timeout: TimeInterval = 15) -> Bool {
        app.terminate()
        let deadline = Date().addingTimeInterval(timeout)
        while !app.isTerminated && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return app.isTerminated
    }

    private static func showCouldNotClose() {
        prepareForAlert()
        let alert = NSAlert()
        alert.messageText = "기존 Wiret을 종료하지 못했습니다"
        alert.informativeText = "실행 중인 Wiret을 직접 종료한 뒤 다시 열어주세요."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "확인")
        alert.runModal()
    }

    /// 업데이트 후 재실행용 셸 인자. 이 프로세스가 끝난 뒤에 새 앱을 열어야
    /// 위의 단일 실행 검사가 방금 업데이트한 앱을 "기존 인스턴스"로 오해해 종료시키지 않는다.
    /// 경로와 pid는 스크립트에 끼워 넣지 않고 인자($0, $1)로 넘겨 따옴표 문제를 피한다.
    static func relaunchArguments(bundlePath: String, pid: pid_t) -> [String] {
        // 0.2초 간격으로 최대 150번(약 30초) 기다린다.
        let script = "i=0; while kill -0 \"$1\" 2>/dev/null && [ \"$i\" -lt 150 ]; do sleep 0.2; i=$((i+1)); done; open \"$0\""
        return ["-c", script, bundlePath, String(pid)]
    }
}
