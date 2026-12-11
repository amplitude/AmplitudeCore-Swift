//
//  ConsoleLogger.swift
//
//
//  Created by Marvin Liu on 10/28/22.
//

import OSLog

public final class OSLogger: CoreLogger {

    public let logLevel: LogLevel
    private let logger: OSLog
    private let sink: (@Sendable (OSLogType, String) -> Void)?

    public init(logLevel: LogLevel = .off) {
        self.logLevel = logLevel
        self.logger = OSLog(subsystem: "Amplitude", category: "Logging")
        self.sink = nil
    }

    // Tests: receives each line instead of os_log.
    init(logLevel: LogLevel, sink: @escaping @Sendable (OSLogType, String) -> Void) {
        self.logLevel = logLevel
        self.logger = OSLog(subsystem: "Amplitude", category: "Logging")
        self.sink = sink
    }

    public func error(message: String) {
        log(.error, message)
    }

    public func warn(message: String) {
        log(.warn, message)
    }

    public func log(message: String) {
        log(.log, message)
    }

    public func debug(message: String) {
        log(.debug, message)
    }

    public func log(_ logLevel: LogLevel, _ message: String) {
        guard shouldLog(logLevel) else {
            return
        }

        let logType: OSLogType
        switch logLevel {
        case .debug:
            logType = .debug
        case .log:
            logType = .info
        case .warn:
            logType = .default
        case .error:
            logType = .error
        case .off:
            logType = .error
        }

        if let sink {
            sink(logType, "\(logLevel.logPrefix): \(message)")
            return
        }
        os_log("%@: %@", log: logger, type: logType, logLevel.logPrefix, message)
    }

    // A message is written when it is no more verbose than the configured level.
    // `.off` is not a message level, and an `.off` logger writes nothing.
    func shouldLog(_ messageLevel: LogLevel) -> Bool {
        messageLevel != .off && messageLevel <= logLevel
    }
}
