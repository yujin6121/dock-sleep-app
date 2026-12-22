import os

// MARK: - 로깅 (OSLog)

enum DockLog {
    private static let logger = Logger(subsystem: appBundleID, category: "DockSleep")

    static func write(_ message: String) {
        if message.hasPrefix("ERROR") {
            logger.error("\(message, privacy: .public)")
        } else if message.hasPrefix("RAW") {
            // RAW 로그는 사용자가 설정에서 명시적으로 켠 경우에만 출력되므로 info 레벨 + .public으로 기록
            logger.info("\(message, privacy: .public)")
        } else {
            logger.info("\(message, privacy: .public)")
        }
    }
}