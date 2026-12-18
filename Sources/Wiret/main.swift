import AppKit

let app = NSApplication.shared
// 같은 앱이 이미 실행 중이면 여기서 정리하고 끝낸다. AppDelegate가 코디네이터를 시작하기 전에 해야
// 두 프로세스가 동시에 자동 녹음을 예약하지 않는다.
SingleInstance.enforce()
let delegate = AppDelegate()
app.delegate = delegate
// 메뉴 막대가 가득 차면 macOS가 상태 막대 아이콘을 노치 뒤로 숨긴다. 그래도 언제든 열 수 있도록
// Dock에도 아이콘을 둔다.
app.setActivationPolicy(.regular)
app.run()
