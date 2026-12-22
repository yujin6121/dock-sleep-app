import Combine
import Foundation

// MARK: - 설정 키

let appBundleID = "com.yujin.hpdocksleep"

// MARK: - Dock / HID 상수 (매직넘버 상수화)

enum DockDevice {
    static let vendorID: Int32 = 0x03F0
    static let productID: Int32 = 0x046B
}

enum HIDConstants {
    /// Generic Desktop Page (0x01)
    static let genericDesktopPage: UInt32 = 0x01
    /// System Control — Sleep usage (0x82)
    static let systemSleepUsage: UInt32 = 0x82
    /// HID value when sleep button is pressed
    static let pressedValue: UInt8 = 0x01
}

enum SettingsKeys {
    static let monitoringEnabled = "monitoringEnabled"
    static let debounceSeconds = "debounceSeconds"
    static let rawLoggingEnabled = "rawLoggingEnabled"
    static let appLanguage = "appLanguage"
}

// MARK: - 기본값 (단일 소스)

enum DefaultSettings {
    static let monitoringEnabled = true
    static let rawLoggingEnabled = false
    static let debounceSeconds = 3.0
}

enum DebounceLimits {
    static let lowerBound = 0.0
    static let upperBound = 30.0
}

// MARK: - Localization

enum AppLanguage: String {
    case korean = "ko"
    case english = "en"
}

func tr(_ ko: String, _ en: String) -> String {
    SettingsStore.shared.language == .english ? en : ko
}

// MARK: - 설정 저장소 (UserDefaults 단일 창구)

final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    @Published var monitoringEnabled: Bool {
        didSet {
            guard monitoringEnabled != oldValue else { return }
            UserDefaults.standard.set(monitoringEnabled, forKey: SettingsKeys.monitoringEnabled)
        }
    }

    @Published var rawLoggingEnabled: Bool {
        didSet {
            guard rawLoggingEnabled != oldValue else { return }
            UserDefaults.standard.set(rawLoggingEnabled, forKey: SettingsKeys.rawLoggingEnabled)
        }
    }

    var debounceSeconds: Double {
        get { _debounceSeconds }
        set {
            let clamped = min(max(newValue, DebounceLimits.lowerBound), DebounceLimits.upperBound)
            guard clamped != _debounceSeconds else { return }
            _debounceSeconds = clamped
            UserDefaults.standard.set(clamped, forKey: SettingsKeys.debounceSeconds)
        }
    }

    @Published private var _debounceSeconds: Double

    @Published var language: AppLanguage {
        didSet {
            guard language != oldValue else { return }
            UserDefaults.standard.set(language.rawValue, forKey: SettingsKeys.appLanguage)
        }
    }

    private init() {
        UserDefaults.standard.register(defaults: [
            SettingsKeys.monitoringEnabled: DefaultSettings.monitoringEnabled,
            SettingsKeys.rawLoggingEnabled: DefaultSettings.rawLoggingEnabled,
            SettingsKeys.debounceSeconds: DefaultSettings.debounceSeconds,
        ])

        monitoringEnabled = UserDefaults.standard.bool(forKey: SettingsKeys.monitoringEnabled)
        rawLoggingEnabled = UserDefaults.standard.bool(forKey: SettingsKeys.rawLoggingEnabled)
        _debounceSeconds = min(max(
            UserDefaults.standard.double(forKey: SettingsKeys.debounceSeconds),
            DebounceLimits.lowerBound
        ), DebounceLimits.upperBound)

        if let raw = UserDefaults.standard.string(forKey: SettingsKeys.appLanguage),
           let saved = AppLanguage(rawValue: raw) {
            language = saved
        } else {
            let prefersKorean = Locale.preferredLanguages.first?.hasPrefix("ko") ?? true
            language = prefersKorean ? .korean : .english
        }
    }
}