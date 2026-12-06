import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// 메뉴 막대가 가득 차면 macOS가 상태 막대 아이콘을 노치 뒤로 숨긴다. 그래도 언제든 열 수 있도록
// Dock에도 아이콘을 둔다.
app.setActivationPolicy(.regular)
app.run()
