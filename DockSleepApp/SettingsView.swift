import Cocoa
import ServiceManagement
import SwiftUI

// MARK: - Settings View (SwiftUI)

final class SettingsModel: ObservableObject {
    @Published var launchAtLogin: Bool = false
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
                Toggle(isOn: $settings.rawLoggingEnabled) {
                    Text(tr("RAW 로그 기록", "Log RAW data"))
                    Text(tr("독이 보내는 원시 신호를 로그 파일에 남깁니다", "Record raw HID reports from the dock to the log file"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                HStack {
                    Text(tr("연속 절전 방지", "Debounce"))
                    Spacer()
                    TextField("", value: debounceBinding, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .frame(width: 48)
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
                    Text(tr("모니터링 대상: VID 03F0 · PID 046B", "Target: VID 03F0 · PID 046B"))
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
        if #available(macOS 13.0, *) {
            model.launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func toggleLaunchAtLogin(_ enabled: Bool) {
        guard #available(macOS 13.0, *) else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            model.launchAtLogin = enabled
            NotificationCenter.default.post(name: .monitoringChanged, object: nil, userInfo: ["launchLogin": enabled])
        } catch {
            model.launchAtLogin = SMAppService.mainApp.status == .enabled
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