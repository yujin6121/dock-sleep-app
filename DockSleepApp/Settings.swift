import Combine
import Foundation

// MARK: - 설정 키

let appBundleID = "com.yujin.hpdocksleep"

let dockVendorID: Int32 = 0x03F0
let dockProductID: Int32 = 0x046B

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
    SettingsStore.currentLanguage == .english ? en : ko
}

func tr(_ dict: [AppLanguage: String]) -> String {
    dict[SettingsStore.currentLanguage] ?? dict[.korean] ?? ""
}

extension Notification.Name {
    static let monitoringChanged = Notification.Name("\(appBundleID).monitoringChanged")
    static let languageChanged = Notification.Name("\(appBundleID).languageChanged")
}

// MARK: - 설정 기본값 등록

func registerDefaults() {
    UserDefaults.standard.register(defaults: [
        SettingsKeys.monitoringEnabled: DefaultSettings.monitoringEnabled,
        SettingsKeys.rawLoggingEnabled: DefaultSettings.rawLoggingEnabled,
        SettingsKeys.debounceSeconds: DefaultSettings.debounceSeconds,
    ])
}

// MARK: - 설정 저장소 (UserDefaults 단일 창구)

final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    static var currentLanguage: AppLanguage {
        let raw = UserDefaults.standard.string(forKey: SettingsKeys.appLanguage)
        return raw == AppLanguage.english.rawValue ? .english : .korean
    }

    @Published var monitoringEnabled: Bool {
        didSet {
            guard monitoringEnabled != oldValue else { return }
            UserDefaults.standard.set(monitoringEnabled, forKey: SettingsKeys.monitoringEnabled)
            NotificationCenter.default.post(name: .monitoringChanged, object: nil, userInfo: ["enabled": monitoringEnabled])
        }
    }

    @Published var rawLoggingEnabled: Bool {
        didSet {
            guard rawLoggingEnabled != oldValue else { return }
            UserDefaults.standard.set(rawLoggingEnabled, forKey: SettingsKeys.rawLoggingEnabled)
            NotificationCenter.default.post(name: .monitoringChanged, object: nil, userInfo: ["rawLogging": rawLoggingEnabled])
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
            NotificationCenter.default.post(name: .languageChanged, object: nil)
        }
    }

    private init() {
        monitoringEnabled = UserDefaults.standard.object(forKey: SettingsKeys.monitoringEnabled) as? Bool ?? DefaultSettings.monitoringEnabled
        rawLoggingEnabled = UserDefaults.standard.object(forKey: SettingsKeys.rawLoggingEnabled) as? Bool ?? DefaultSettings.rawLoggingEnabled
        _debounceSeconds = min(max(
            UserDefaults.standard.object(forKey: SettingsKeys.debounceSeconds) as? Double ?? DefaultSettings.debounceSeconds,
            DebounceLimits.lowerBound
        ), DebounceLimits.upperBound)
        language = Self.currentLanguage
    }
}