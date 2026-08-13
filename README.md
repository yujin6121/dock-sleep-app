# Dock Sleep App

HP USB-C Dock G5의 절전 버튼 신호를 감지해 Mac을 잠드는 macOS 메뉴바 앱입니다.

*A macOS menu-bar app that detects the sleep-button signal from the HP USB-C Dock G5 and puts your Mac to sleep.*

## 기능 / Features

- 독에 내장된 절전 버튼(HID usage `0x82`)을 누르면 `pmset sleepnow` 실행
  Runs `pmset sleepnow` when the dock's built-in sleep button (HID usage `0x82`) is pressed.
- 독 연결/해제 상태를 메뉴바에서 표시
  Shows the dock's connected/disconnected status in the menu bar.
- 연속 절전 방지(디바운스) 설정 — 버튼을 연속으로 눌러도 중복으로 잠들지 않음
  Debounce setting to avoid triggering sleep multiple times on repeated presses.
- 로그인 시 자동 실행 (`/Applications`에 설치 시 동작)
  Launch at login (requires the app to be installed in `/Applications`).
- RAW HID 로그 기록 (디버깅용)
  Optional RAW HID logging for debugging.
- 한국어 / English 언어 전환
  Korean / English language switching.

## 요구 사항 / Requirements

- macOS 14.0 이상 / macOS 14.0 or later
- Apple Silicon / Intel 모두 지원 (`make universal`로 유니버설 빌드)
  Works on both Apple Silicon and Intel Macs. (`make universal` builds a universal binary)

## 설치 / Installation

1. [Release](#)에서 앱을 다운로드하거나 아래 "빌드"를 참고해 직접 빌드합니다.
   Download from [Release](#), or build it yourself using the instructions under "Build" below.
2. 앱을 `/Applications`로 이동합니다 (로그인 항목 등록에 필요).
   Move the app to `/Applications` (required for the login-item registration).
3. 앱이 독의 절전 신호를 감지하려면 macOS의 **입력 모니터링 권한**이 필요합니다. 시스템 설정에서 직접 켜야 합니다.
   The app needs macOS **Input Monitoring** permission to detect the dock's sleep signal. Enable it manually in System Settings.

> 권한이 없어도 앱은 실행되지만 절전 신호는 감지되지 않습니다. 오류는 통합 로그에 남습니다.
> The app still runs without the permission, but it will not detect the sleep signal. Errors are written to the system log.

## 사용법 / Usage

- 메뉴바의 달 아이콘(`moon.zzz`)을 클릭하면 연결 상태와 메뉴가 표시됩니다.
  Click the moon icon (`moon.zzz`) in the menu bar to see the connection status and menu.
- `설정...`(⌘,)에서 기능/디바운스/자동 실행/RAW 로그/언어를 변경할 수 있습니다.
  Open `Settings…` (⌘,) to change monitoring, debounce, launch-at-login, RAW logging, and language.

## 빌드 / Build

`Makefile`을 사용합니다. Xcode 프로젝트 불필요.
Built with the included `Makefile`. No Xcode project needed.

```bash
make build          # 로컬 빌드 (ad-hoc 서명) → build/Dock Sleep App.app
make run            # 빌드 후 실행
make open           # 재빌드 없이 기존 앱 열기 (입력 모니터링 권한 유지용)
make universal      # arm64 + x86_64 유니버설 빌드
make icon           # 앱 아이콘(AppIcon.icns) 재생성
```

빌드 옵션: `VERSION=1.1 BUILD_NUMBER=2`로 버전을 지정할 수 있습니다 (기본 1.0 / 1).
버전과 아이콘은 빌드 시 `Contents/Info.plist`와 `Contents/Resources/AppIcon.icns`에 자동 반영됩니다.

간단한 `.app` 번들 구조:
A minimal `.app` bundle looks like:

```
build/Dock Sleep App.app/
└── Contents/
    ├── Info.plist
    ├── Resources/
    │   └── AppIcon.icns
    └── MacOS/
        └── DockSleepApp
```

## 배포 / Distribution

배포(외부 공유) 시 **Developer ID 서명 + notarization**이 필요합니다.
For external distribution you need **Developer ID signing + notarization**.

```bash
make notarize \
  SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
  APPLE_ID=you@example.com \
  APPLE_PASSWORD=xxxx-xxxx-xxxx-xxxx \
  TEAM_ID=XXXXXXXXXX
```

> 서명/노타라이즈는 Apple 개발자 계정(연간)이 필요합니다. ad-hoc 서명으로는 본인 Mac에서만 Gatekeeper 통과 없이 실행됩니다. `/Applications` 배치와 함께 배포 시엔 위 절차 필수입니다.
> Signing/notarization require a paid Apple Developer account. Ad-hoc signed builds only run locally without Gatekeeper warnings; use the steps above when distributing.
> Code signing (`codesign`) and notarization for distribution are required separately. Redistribution needs placement in `/Applications` and proper signing.

## 로그 / Logs

`os.Logger`(`subsystem: com.yujin.hpdocksleep`, `category: DockSleep`)로 기록됩니다.
Logged via `os.Logger` (`subsystem: com.yujin.hpdocksleep`, `category: DockSleep`).

```bash
log show --predicate 'subsystem == "com.yujin.hpdocksleep"' --last 10m
```

`ERROR` 접두사 메시지는 error 레벨, 나머지는 info 레벨로 기록됩니다.
Messages prefixed with `ERROR` are logged at error level; everything else at info level.

## 라이선스 / License

이 프로젝트는 [Apache License 2.0](LICENSE) 하에 배포됩니다.
This project is distributed under the [Apache License 2.0](LICENSE).

## 프로젝트 구조 / Project Structure

```
DockSleepApp/
├── main.swift            # 진입점 / Entry point
├── AppDelegate.swift     # 메뉴바, HID 이벤트 처리, 절전 트리거, 설정 창
│                         # Menu bar, HID event handling, sleep trigger, settings window
├── HIDMonitor.swift      # IOHIDManager 생성/콜백/디바이스 추적
│                         # IOHIDManager setup, callbacks, device tracking
├── SettingsView.swift    # SwiftUI 설정 UI / SwiftUI settings UI
├── Settings.swift        # 설정 키, 기본값, 현지화, SettingsStore
│                         # Settings keys, defaults, localization, SettingsStore
├── Logging.swift         # OSLog 래퍼 / OSLog wrapper
└── Info.plist
```