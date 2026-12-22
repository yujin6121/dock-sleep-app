import Cocoa
import ServiceManagement
import SwiftUI

// MARK: - Settings View (SwiftUI)

// launchAtLogin은 SMAppService 상태를 반영 — 현재 SDK의 SwiftUI @State는 SwiftUIMacros 플러그인을 요구하므로
// swiftc 단독 빌드에서는 ObservableObject로 분리한다.
final class SettingsModel: ObservableObject {
    @Published var launchAtLogin: Bool = false
    @Published var requiresApproval: Bool = false
}

struct SettingsView: View {
    @ObservedObject private var settings = SettingsStore.shared
    @StateObject private var model = SettingsModel()

    private var debounceRange: ClosedRange<Double> { DebounceLimits.lowerBound...DebounceLimits.upperBound }

    private var debounceBinding: Binding<Double> {
        Binding(
            get: { settings.debounceSeconds },
            set: { settings.debounceSeconds = min(max($0, debounceRange.lowerBound), debounceRange.upperBound) }
        )
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { model.launchAtLogin },
            set: { toggleLaunchAtLogin($0) }
        )
    }

    var body: some View {
        Form {
            Section {
                Picker(tr("언어", "Language"), selection: $settings.language) {
                    Text("한국어").tag(AppLanguage.korean)
                    Text("English").tag(AppLanguage.english)
                }
            }

            Section {
                Toggle(tr("기능 켜기/끄기", "Monitor Dock"), isOn: $settings.monitoringEnabled)
                Toggle(isOn: launchAtLoginBinding) {
                    Text(tr("로그인 시 자동 실행", "Launch at Login"))
                    Text(tr("맥 로그인할 때 이 앱을 자동으로 시작합니다", "Automatically start this app when you log in to your Mac"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if model.requiresApproval {
                    HStack {
                        Text(tr("시스템 설정에서 로그인 항목 승인이 필요합니다.", "Approval is required in System Settings to enable Login Items."))
                            .font(.caption)
                            .foregroundStyle(.orange)
                        Spacer()
                        Button(tr("설정 열기", "Open Settings")) {
                            SMAppService.openSystemSettingsLoginItems()
                        }
                        .controlSize(.small)
                    }
                }
                Toggle(isOn: $settings.rawLoggingEnabled) {
                    Text(tr("RAW 로그 기록", "Log RAW data"))
                    Text(tr("독이 보내는 원시 신호를 시스템 로그(OSLog)에 남깁니다", "Record raw HID reports from the dock to the system log (OSLog)"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                HStack {
                    Text(tr("연속 절전 방지", "Debounce"))
                    Spacer()
                    TextField("", value: debounceBinding, format: .number.precision(.fractionLength(0...1)))
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .frame(width: 60)
                    Text(tr("초", "s"))
                        .foregroundStyle(.secondary)
                    Stepper("", value: debounceBinding, in: debounceRange, step: 1)
                        .labelsHidden()
                }
            } footer: {
                Text(tr("절전 버튼을 연속으로 눌러도 잠드는 중복 동작을 방지하는 대기 시간입니다.", "Delay between consecutive sleep triggers to avoid double-sleep."))
            }

            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Label("HP USB-C Dock G5", systemImage: "dock.rectangle")
                        .fontWeight(.medium)
                    Text(tr("모니터링 대상: VID \(String(format: "%04X", DockDevice.vendorID)) · PID \(String(format: "%04X", DockDevice.productID))", "Target: VID \(String(format: "%04X", DockDevice.vendorID)) · PID \(String(format: "%04X", DockDevice.productID))"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .onAppear(perform: refreshLaunchAtLogin)
    }

    private func refreshLaunchAtLogin() {
        let status = SMAppService.mainApp.status
        model.launchAtLogin = (status == .enabled)
        model.requiresApproval = (status == .requiresApproval)
    }

    private func toggleLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refreshLaunchAtLogin()
            DockLog.write(tr("로그인 시 자동 실행: \(enabled ? "등록됨" : "해제됨")", "Launch at login: \(enabled ? "enabled" : "disabled")"))
        } catch {
            refreshLaunchAtLogin()
            let alert = NSAlert()
            alert.messageText = tr("로그인 항목 설정 실패", "Failed to set launch at login")
            alert.informativeText = tr(
                "앱이 /Applications(응용 프로그램) 폴더에 있어야 등록할 수 있습니다.\n오류: \(error.localizedDescription)",
                "The app must be in /Applications to register a login item.\nError: \(error.localizedDescription)"
            )
            alert.runModal()
        }
    }
}