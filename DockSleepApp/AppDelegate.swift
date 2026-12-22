import Cocoa
import Combine
import ServiceManagement
import SwiftUI

// MARK: - App Delegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var hidMonitor: HIDMonitor?
    private var lastTriggerTime: ContinuousClock.Instant?
    private var settingsWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()
    private var sleepProcess: Process?

    private let settingsStore = SettingsStore.shared

    private var dockConnected: Bool = false {
        didSet { updateStatusLabel() }
    }

    private var permissionNeeded: Bool = false {
        didSet { updateStatusLabel(); refreshPermissionItem() }
    }

    private var statusLabel: NSMenuItem!
    private var settingsItem: NSMenuItem!
    private var quitItem: NSMenuItem!
    private var permissionItem: NSMenuItem?
    private var relaunchItem: NSMenuItem?

    var monitoringEnabled: Bool {
        get { settingsStore.monitoringEnabled }
    }

    var debounceSeconds: TimeInterval {
        get { settingsStore.debounceSeconds }
    }

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        setupHIDMonitoring()
        observeSettingsChanges()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hidMonitor?.stop()
        cancellables.removeAll()
        if let proc = sleepProcess, proc.isRunning {
            proc.terminate()
        }
    }

    deinit {
        cancellables.removeAll()
        hidMonitor?.stop()
    }

    // MARK: - HID monitoring

    private func setupHIDMonitoring() {
        let access = HIDMonitor.checkInputMonitoringAccess()
        let monitor = HIDMonitor()
        monitor.onEvent = { [weak self] event in
            self?.handleHIDEvent(event)
        }
        let openResult = monitor.start(vendorID: DockDevice.vendorID, productID: DockDevice.productID)
        hidMonitor = monitor

        if access == kIOHIDAccessTypeDenied || openResult != kIOReturnSuccess {
            permissionNeeded = true
            DockLog.write("ERROR: HID 디바이스 열기 실패 또는 권한 거부 (access=\(access.rawValue), openResult=\(openResult)). Input Monitoring 권한이 필요합니다.")
        } else {
            permissionNeeded = false
        }

        DockLog.write("독 절전 신호 감시 시작 (메뉴바)")
    }

    private func handleHIDEvent(_ event: HIDMonitor.Event) {
        switch event {
        case .connected:
            dockConnected = true
            DockLog.write("독(HP USB-C Dock G5) 연결됨")
        case .disconnected:
            dockConnected = false
            DockLog.write("독(HP USB-C Dock G5) 연결 해제됨")
        case .input(let page, let usage, let valueByte, let bytes):
            dockReceivedInput(page: page, usage: usage, valueByte: valueByte, bytes: bytes)
        }
    }

    private func dockReceivedInput(page: UInt32, usage: UInt32, valueByte: UInt8, bytes: [UInt8]) {
        guard monitoringEnabled else { return }

        if settingsStore.rawLoggingEnabled {
            let rawHex = bytes.map { String(format: "0x%02x", $0) }.joined(separator: " ")
            DockLog.write("RAW(\(rawHex)) elem page=0x\(String(format: "%02x", page)) usage=0x\(String(format: "%02x", usage))")
        }

        guard page == HIDConstants.genericDesktopPage,
              usage == HIDConstants.systemSleepUsage,
              !bytes.isEmpty,
              valueByte == HIDConstants.pressedValue else { return }

        let now = ContinuousClock.now
        if let last = lastTriggerTime, last.duration(to: now) < .seconds(debounceSeconds) {
            return
        }
        lastTriggerTime = now
        triggerSleep(self)
    }

    // MARK: - Status bar

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "moon.zzz.fill", accessibilityDescription: "Dock Sleep App")
            button.image?.isTemplate = true
        }

        let menu = NSMenu()
        menu.autoenablesItems = false

        statusLabel = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        statusLabel.isEnabled = false
        menu.addItem(statusLabel)

        menu.addItem(NSMenuItem.separator())

        settingsItem = NSMenuItem(title: "", action: #selector(openSettings(_:)), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(NSMenuItem.separator())

        quitItem = NSMenuItem(title: "", action: #selector(quitApp(_:)), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        refreshMenuTitles()
    }

    private func refreshMenuTitles() {
        settingsItem.title = tr("설정...", "Settings…")
        quitItem.title = tr("종료", "Quit")
        permissionItem?.title = tr("⚠️ 입력 모니터링 권한 필요 — 클릭하여 설정 열기", "⚠️ Input Monitoring permission required — Click to open Settings")
        relaunchItem?.title = tr("권한 허용 후 앱 다시 시작", "Relaunch after granting permission")
        updateStatusLabel()
    }

    private func updateStatusLabel() {
        if permissionNeeded {
            statusLabel.title = tr("⚠️ 권한 필요 — 독 신호 감지 불가", "⚠️ Permission required — dock signal unavailable")
            statusItem.button?.image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: "Permission required")
            statusItem.button?.image?.isTemplate = true
            statusItem.button?.appearsDisabled = false
        } else {
            statusLabel.title = dockConnected
                ? tr("독: 연결됨", "Dock: Connected")
                : tr("독: 연결 안 됨", "Dock: Disconnected")
            statusItem.button?.image = NSImage(systemSymbolName: "moon.zzz.fill", accessibilityDescription: "Dock Sleep App")
            statusItem.button?.image?.isTemplate = true
        }
    }

    private func refreshPermissionItem() {
        guard let menu = statusItem.menu else { return }
        if permissionNeeded {
            if permissionItem == nil {
                let item = NSMenuItem(
                    title: tr("⚠️ 입력 모니터링 권한 필요 — 클릭하여 설정 열기", "⚠️ Input Monitoring permission required — Click to open Settings"),
                    action: #selector(openPrivacySettings(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.image = NSImage(systemSymbolName: "lock.shield", accessibilityDescription: nil)
                // statusLabel 다음 (index 1) 에 삽입
                menu.insertItem(item, at: 1)
                permissionItem = item
            }
            if relaunchItem == nil {
                let item = NSMenuItem(
                    title: tr("권한 허용 후 앱 다시 시작", "Relaunch after granting permission"),
                    action: #selector(relaunchApp(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)
                menu.insertItem(item, at: 2)
                relaunchItem = item
            }
        } else {
            if let item = permissionItem {
                menu.removeItem(item)
                permissionItem = nil
            }
            if let item = relaunchItem {
                menu.removeItem(item)
                relaunchItem = nil
            }
        }
    }

    @objc func relaunchApp(_ sender: Any?) {
        DockLog.write("권한 적용을 위해 앱 재실행 요청")
        let bundlePath = Bundle.main.bundleURL.path
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "sleep 0.5 && open \"$1\"", "_", bundlePath]
        do {
            try process.run()
            NSApplication.shared.terminate(nil)
        } catch {
            DockLog.write("ERROR: 앱 재실행 실패: \(error)")
        }
    }

    @objc func openPrivacySettings(_ sender: Any?) {
        DockLog.write("입력 모니터링 권한 설정 열기 요청")
        // macOS 13+ System Settings, 이전 버전은 System Preferences 모두 대응
        let urls = [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_InputMonitoring",
        ]
        for str in urls {
            if let url = URL(string: str), NSWorkspace.shared.open(url) {
                return
            }
        }
        // fallback: 일반 보안 설정
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Settings sync

    private func observeSettingsChanges() {
        settingsStore.$monitoringEnabled
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { enabled in
                DockLog.write(tr("절전 기능: \(enabled ? "켜짐" : "꺼짐")", "Sleep monitor: \(enabled ? "ON" : "OFF")"))
            }
            .store(in: &cancellables)

        settingsStore.$rawLoggingEnabled
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { raw in
                DockLog.write(tr("RAW 로그: \(raw ? "켜짐" : "꺼짐")", "RAW logging: \(raw ? "ON" : "OFF")"))
            }
            .store(in: &cancellables)

        settingsStore.$language
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.refreshMenuTitles()
                if let window = self.settingsWindow {
                    window.title = tr("Dock Sleep App 설정", "Dock Sleep App Settings")
                    if let contentView = window.contentViewController?.view {
                        contentView.layoutSubtreeIfNeeded()
                        window.setContentSize(contentView.fittingSize)
                    }
                }
            }
            .store(in: &cancellables)
    }

// MARK: - Actions

    @objc func triggerSleep(_ sender: Any?) {
        DockLog.write("절전 신호 감지 → pmset sleepnow 실행")

        // 이전 pmset 프로세스가 아직 실행 중이면 중복 실행 방지
        if let proc = sleepProcess, proc.isRunning {
            DockLog.write("pmset 이미 실행 중 — 중복 호출 무시")
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["sleepnow"]
        process.terminationHandler = { [weak self] proc in
            DockLog.write("sleepnow 종료 (exit \(proc.terminationStatus))")
            DispatchQueue.main.async {
                if self?.sleepProcess === proc {
                    self?.sleepProcess = nil
                }
            }
        }
        sleepProcess = process
        do {
            try process.run()
        } catch {
            DockLog.write("pmset 실행 실패: \(error)")
            sleepProcess = nil
        }
    }

    @objc func quitApp(_ sender: Any?) {
        DockLog.write("앱 종료")
        NSApplication.shared.terminate(nil)
    }

    // MARK: - Settings window (SwiftUI hosting)

    @objc func openSettings(_ sender: Any?) {
        DockLog.write("설정 창 열기 요청")

        NSApp.activate()

        if settingsWindow == nil {
            let settingsView = SettingsView()
            let hosting = NSHostingController(rootView: settingsView)
            let window = NSWindow(contentViewController: hosting)
            window.title = tr("Dock Sleep App 설정", "Dock Sleep App Settings")
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.isMovableByWindowBackground = false
            window.setContentSize(hosting.view.fittingSize)
            settingsWindow = window
            DockLog.write("설정 창 생성 완료 (크기 \(hosting.view.fittingSize))")
        }

        settingsWindow?.center()
        settingsWindow?.makeKeyAndOrderFront(nil)
        DockLog.write("설정 창 표시: \(settingsWindow != nil)")
    }
}