import Cocoa

// MARK: - Entry Point
//
// NSApplication.delegate는 weak(assign) 참조이므로, AppDelegate를 지역 변수에만 두면
// run() 직후 해제되어 콜백이 끊긴다. 탑레벨 `let delegate`로 프로세스 생존 동안 강한 참조를 유지한다.

let currentPID = ProcessInfo.processInfo.processIdentifier
let alreadyRunning = NSRunningApplication.runningApplications(withBundleIdentifier: appBundleID)
    .contains { $0.processIdentifier != currentPID && !$0.isTerminated }
if alreadyRunning {
    DockLog.write("이미 실행 중인 인스턴스가 있어 종료합니다.")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
// delegate에 대한 탑레벨 강한 참조가 앱 종료까지 유지됨 — 제거하지 말 것