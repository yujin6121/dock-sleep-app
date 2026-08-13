# ============================================================
# HP Dock Sleep — build & distribution
# ============================================================
# 사용 예:
#   make build            로컬 빌드 (ad-hoc 서명)
#   make run              빌드 후 실행
#   make icon             앱 아이콘(AppIcon.icns) 생성
#   make sign             Developer ID 서명 (SIGN_IDENTITY 지정 시)
#   make notarize         서명 + notarization + stapling
#   make universal        arm64 + x86_64 유니버설 빌드
#   make clean            build/ 제거
#
# 배포 시 환경 변수:
#   SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
#   APPLE_ID=you@example.com
#   APPLE_PASSWORD=xxxx-xxxx-xxxx-xxxx   (Apple ID 앱 암호)
#   TEAM_ID=XXXXXXXXXX
#
# 빌드 옵션:
#   VERSION       앱 버전 (CFBundleShortVersionString, 기본 1.0)
#   BUILD_NUMBER  빌드 번호 (CFBundleVersion, 기본 1)
#
# 참고: APPLE_PASSWORD는 셸에서 export 하거나 make 인자로 넘기되,
# notarytool에는 --password-env(환경변수)로 전달되어 프로세스 인자에 노출되지 않습니다.
# ============================================================

APP          := Dock Sleep App
APP_BASE     := DockSleepApp
BUNDLE_ID    := com.yujin.hpdocksleep
BUILD_DIR    := build
BUNDLE       := $(BUILD_DIR)/$(APP).app
CONTENTS     := $(BUNDLE)/Contents
MACOS_DIR    := $(CONTENTS)/MacOS
RESOURCES    := $(APP_BASE)/Resources
ICON         := $(RESOURCES)/AppIcon.icns

VERSION      ?= 1.0
BUILD_NUMBER ?= 1

SOURCES      := $(APP_BASE)/main.swift \
                $(APP_BASE)/Settings.swift \
                $(APP_BASE)/Logging.swift \
                $(APP_BASE)/HIDMonitor.swift \
                $(APP_BASE)/SettingsView.swift \
                $(APP_BASE)/AppDelegate.swift
PLIST        := $(APP_BASE)/Info.plist

MIN_MACOS    ?= 14.0
UNAME_M      := $(shell uname -m)
ARCH         ?= $(if $(filter arm64,$(UNAME_M)),arm64,x86_64)
EXECUTABLE   := DockSleepApp

SIGN_IDENTITY  ?= -
APPLE_ID       ?=
APPLE_PASSWORD ?=
TEAM_ID        ?=

.PHONY: all build run sign notarize universal clean icon
all: build

define set_version
	/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $(VERSION)" "$(CONTENTS)/Info.plist"
	/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $(BUILD_NUMBER)" "$(CONTENTS)/Info.plist"
endef

define copy_resources
	@cp -R "$(RESOURCES)" "$(CONTENTS)/Resources"
endef

# Apple Silicon은 서명된 앱을 요구하므로, 빌드 직후 번들 전체를
# 올바른 번들 ID로 서명한다 (기본 SIGN_IDENTITY="-" = ad-hoc).
define sign_bundle
	@codesign --force --sign "$(SIGN_IDENTITY)" --identifier "$(BUNDLE_ID)" "$(BUNDLE)"
endef

build: $(ICON)
	@echo "==> Building $(APP) (macOS $(MIN_MACOS), $(ARCH), v$(VERSION))"
	@rm -rf "$(BUNDLE)"
	@mkdir -p "$(MACOS_DIR)"
	swiftc -O -o "$(MACOS_DIR)/$(EXECUTABLE)" $(SOURCES) \
		-framework Cocoa -framework IOKit -framework ServiceManagement -framework SwiftUI \
		-target $(ARCH)-apple-macos$(MIN_MACOS)
	cp "$(PLIST)" "$(CONTENTS)/Info.plist"
	$(set_version)
	$(copy_resources)
	$(sign_bundle)
	@echo "==> $(BUNDLE) created"

run: build
	open "$(BUNDLE)"

# 재빌드 없이 기존 번들을 엽니다.
# 입력 모니터링 권한은 앱 코드 서명에 묶여 있어, 재빌드하면 권한이 초기화됩니다.
# 권한을 허용한 뒤에는 이 명령으로 같은 바이너리를 다시 열어야 권한이 유지됩니다.
open:
	@test -d "$(BUNDLE)" || (echo "ERROR: 빌드된 앱이 없습니다. 먼저 'make build' 또는 'make universal' 하세요." && exit 1)
	open "$(BUNDLE)"

sign: build
	@echo "==> Signing with identity '$(SIGN_IDENTITY)'"
	codesign --force --options runtime --timestamp --sign "$(SIGN_IDENTITY)" --identifier "$(BUNDLE_ID)" "$(BUNDLE)"
	codesign --verify --strict --deep "$(BUNDLE)"
	codesign -dv --verbose=2 "$(BUNDLE)"
	@echo "==> Signature verified"

notarize: sign
	@test -n "$(APPLE_ID)"     || (echo "ERROR: APPLE_ID not set"     && exit 1)
	@test -n "$(APPLE_PASSWORD)" || (echo "ERROR: APPLE_PASSWORD not set" && exit 1)
	@test -n "$(TEAM_ID)"      || (echo "ERROR: TEAM_ID not set"      && exit 1)
	@echo "==> Submitting for notarization..."
	NOTARY_PASSWORD="$(APPLE_PASSWORD)" xcrun notarytool submit "$(BUNDLE)" \
		--apple-id "$(APPLE_ID)" --password-env NOTARY_PASSWORD --team-id "$(TEAM_ID)" --wait
	xcrun stapler staple "$(BUNDLE)"
	@echo "==> Notarization + stapling complete: $(BUNDLE)"

universal: $(ICON)
	@echo "==> Building universal binary (arm64 + x86_64)"
	@rm -rf "$(BUILD_DIR)/arm64" "$(BUILD_DIR)/x86_64" "$(BUNDLE)"
	@mkdir -p "$(BUILD_DIR)/arm64" "$(BUILD_DIR)/x86_64" "$(MACOS_DIR)"
	swiftc -O -o "$(BUILD_DIR)/arm64/dock-arm64" $(SOURCES) \
		-framework Cocoa -framework IOKit -framework ServiceManagement -framework SwiftUI \
		-target arm64-apple-macos$(MIN_MACOS)
	swiftc -O -o "$(BUILD_DIR)/x86_64/dock-x86_64" $(SOURCES) \
		-framework Cocoa -framework IOKit -framework ServiceManagement -framework SwiftUI \
		-target x86_64-apple-macos$(MIN_MACOS)
	lipo -create "$(BUILD_DIR)/arm64/dock-arm64" "$(BUILD_DIR)/x86_64/dock-x86_64" \
		-output "$(MACOS_DIR)/$(EXECUTABLE)"
	cp "$(PLIST)" "$(CONTENTS)/Info.plist"
	$(set_version)
	$(copy_resources)
	$(sign_bundle)
	rm -rf "$(BUILD_DIR)/arm64" "$(BUILD_DIR)/x86_64"
	@echo "==> Universal $(BUNDLE) created"

$(ICON): scripts/make_icon.swift
	@echo "==> Generating app icon"
	@mkdir -p "$(RESOURCES)"
	@rm -rf "$(BUILD_DIR)/AppIcon.iconset"
	swift scripts/make_icon.swift "$(BUILD_DIR)/AppIcon.iconset"
	iconutil -c icns "$(BUILD_DIR)/AppIcon.iconset" -o "$(ICON)"
	@echo "==> $(ICON) created"

icon: $(ICON)

clean:
	rm -rf "$(BUILD_DIR)"