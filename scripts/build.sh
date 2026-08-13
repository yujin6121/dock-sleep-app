#!/usr/bin/env bash
#
# Dock Sleep App 빌드 스크립트 (Makefile 래퍼)
#
# 사용법:
#   ./scripts/build.sh [명령]
#
# 명령:
#   build       로컬 빌드 (기본값)
#   run         빌드 후 실행
#   open        재빌드 없이 기존 앱 열기 (권한 유지용)
#   icon        앱 아이콘(AppIcon.icns) 재생성
#   universal   arm64 + x86_64 유니버설 빌드
#   sign        Developer ID 서명 (SIGN_IDENTITY 필요)
#   notarize    서명 + notarization + stapling (APPLE_ID, APPLE_PASSWORD, TEAM_ID 필요)
#   clean       build/ 제거
#   help        도움말 출력
#
# 환경 변수 (make로 그대로 전달):
#   VERSION, BUILD_NUMBER, SIGN_IDENTITY, APPLE_ID, APPLE_PASSWORD, TEAM_ID

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

cd "${PROJECT_DIR}"

CMD="${1:-build}"

case "${CMD}" in
    build|run|open|icon|universal|sign|notarize|clean)
        make "${CMD}"
        ;;
    help|-h|--help)
        sed -n '2,17p' "${BASH_SOURCE[0]}"
        ;;
    *)
        echo "알 수 없는 명령: ${CMD}" >&2
        echo "사용법: ${BASH_SOURCE[0]} [build|run|open|icon|universal|sign|notarize|clean|help]" >&2
        exit 1
        ;;
esac