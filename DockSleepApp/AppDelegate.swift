import Cocoa
import ServiceManagement
import SwiftUI

// MARK: - App Delegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var hidMonitor: HIDMonitor?
    private var lastTriggerTime: TimeInterval = 0
    private var settingsWindow: NSWindow?

    private let settingsStore = SettingsStore.shared

    private var dockConnected: Bool = false {
        didSet { updateStatusLabel() }
    }

    private var statusLabel: NSMenuItem!
    private var settingsItem: NSMenuItem!
    private var quitItem: NSMenuItem!

    var monitoringEnabled: Bool {
        get { settingsStore.monitoringEnabled }
    }

    var debounceSeconds: TimeInterval {
        get { settingsStore.debounceSeconds }
    }

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        registerDefaults()
        setupStatusItem()
        setupHIDMonitoring()
        observeSettingsChanges()
        observeLanguageChanges()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hidMonitor?.stop()
    }

    // MARK: - HID monitoring

    private func setupHIDMonitoring() {
        let monitor = HIDMonitor()
        monitor.onEvent = { [weak self] event in
            self?.handleHIDEvent(event)
        }
        let openResult = monitor.start(vendorID: dockVendorID, productID: dockProductID)
        hidMonitor = monitor

        if openResult != kIOReturnSuccess {
            DockLog.write("ERROR: HID 디바이스 열기 실패 (코드 \(openResult)). Input Monitoring 권한이 필요할 수 있습니다.")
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

        if UserDefaults.standard.bool(forKey: SettingsKeys.rawLoggingEnabled) {
            let rawHex = bytes.map { String(format: "0x%02x", $0) }.joined(separator: " ")
            DockLog.write("RAW(\(rawHex)) elem page=0x\(String(format: "%02x", page)) usage=0x\(String(format: "%02x", usage))")
        }

        guard page == 0x01, usage == 0x82, !bytes.isEmpty, valueByte == 0x01 else { return }

        let now = Date().timeIntervalSince1970
        if now - lastTriggerTime < debounceSeconds {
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
        updateStatusLabel()
    }

    private func updateStatusLabel() {
        statusLabel.title = dockConnected
            ? tr("독: 연결됨", "Dock: Connected")
            : tr("독: 연결 안 됨", "Dock: Disconnected")
    }

    // MARK: - Settings sync

    private func observeSettingsChanges() {
        NotificationCenter.default.addObserver(forName: .monitoringChanged, object: nil, queue: .main) { note in
            if let enabled = note.userInfo?["enabled"] as? Bool {
                DockLog.write(tr("절전 기능: \(enabled ? "켜짐" : "꺼짐")", "Sleep monitor: \(enabled ? "ON" : "OFF")"))
            }
            if let raw = note.userInfo?["rawLogging"] as? Bool {
                DockLog.write(tr("RAW 로그: \(raw ? "켜짐" : "꺼짐")", "RAW logging: \(raw ? "ON" : "OFF")"))
            }
            if let login = note.userInfo?["launchLogin"] as? Bool {
                DockLog.write(tr("로그인 시 자동 실행: \(login ? "등록됨" : "해제됨")", "Launch at login: \(login ? "enabled" : "disabled")"))
            }
        }
    }

    private func observeLanguageChanges() {
        NotificationCenter.default.addObserver(forName: .languageChanged, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.refreshMenuTitles()
            self.settingsWindow?.title = tr("Dock Sleep App 설정", "Dock Sleep App Settings")
        }
    }

// MARK: - Actions

    @objc func triggerSleep(_ sender: Any?) {
        DockLog.write("절전 신호 감지 → pmset sleepnow 실행")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["sleepnow"]
        process.terminationHandler = { proc in
            DockLog.write("sleepnow 종료 (exit \(proc.terminationStatus))")
        }
        do {
            try process.run()
        } catch {
            DockLog.write("pmset 실행 실패: \(error)")
        }
    }

    @objc func quitApp(_ sender: Any?) {
        DockLog.write("앱 종료")
        NSApplication.shared.terminate(nil)
    }

    // MARK: - Settings window (SwiftUI hosting)

    @objc func openSettings(_ sender: Any?) {
        DockLog.write("설정 창 열기 요청")

        NSApp.activate(ignoringOtherApps: true)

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