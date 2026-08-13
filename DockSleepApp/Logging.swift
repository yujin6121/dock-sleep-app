import os

// MARK: - 로깅 (OSLog)

enum DockLog {
    private static let logger = Logger(subsystem: appBundleID, category: "DockSleep")

    static func write(_ message: String) {
        if message.hasPrefix("ERROR") {
            logger.error("\(message, privacy: .public)")
        } else {
            logger.info("\(message, privacy: .public)")
        }
    }
}