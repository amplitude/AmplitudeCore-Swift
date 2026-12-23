//
//  OSLoggerTests.swift
//  AmplitudeCore
//

import OSLog
import XCTest
@testable import AmplitudeCore

final class OSLoggerTests: XCTestCase {

    private let messageLevels: [LogLevel] = [.error, .warn, .log, .debug]

    func testErrorLoggerDropsMoreVerboseMessages() {
        let logger = OSLogger(logLevel: .error)

        XCTAssertTrue(logger.shouldLog(.error))
        XCTAssertFalse(logger.shouldLog(.warn))
        XCTAssertFalse(logger.shouldLog(.log))
        XCTAssertFalse(logger.shouldLog(.debug))
    }

    func testOffLoggerDropsEverything() {
        let logger = OSLogger(logLevel: .off)

        for level in messageLevels + [.off] {
            XCTAssertFalse(logger.shouldLog(level), "\(level.logPrefix) passed an .off logger")
        }
    }

    func testDefaultLoggerIsOff() {
        let logger = OSLogger()

        for level in messageLevels {
            XCTAssertFalse(logger.shouldLog(level), "\(level.logPrefix) passed the default logger")
        }
    }

    func testDebugLoggerWritesEveryLevel() {
        let logger = OSLogger(logLevel: .debug)

        for level in messageLevels {
            XCTAssertTrue(logger.shouldLog(level), "\(level.logPrefix) dropped by a .debug logger")
        }
    }

    func testEachLevelWritesItselfAndLessVerboseLevels() {
        for configured in messageLevels {
            let logger = OSLogger(logLevel: configured)
            for level in messageLevels {
                XCTAssertEqual(logger.shouldLog(level), level.rawValue <= configured.rawValue,
                               "\(level.logPrefix) under \(configured.logPrefix)")
            }
        }
    }

    func testOffIsNeverAMessageLevel() {
        for configured in messageLevels {
            XCTAssertFalse(OSLogger(logLevel: configured).shouldLog(.off))
        }
    }

    func testPublicMethodsWriteOnlyAllowedLevels() {
        let written = WrittenLines()
        let warnLogger = OSLogger(logLevel: .warn, sink: { written.append($0, $1) })
        let offLogger = OSLogger(logLevel: .off, sink: { written.append($0, $1) })

        warnLogger.error(message: "e")
        warnLogger.warn(message: "w")
        warnLogger.log(message: "l")
        warnLogger.debug(message: "d")
        offLogger.error(message: "off")

        XCTAssertEqual(written.lines.map(\.line), ["ERROR: e", "WARN: w"])
        XCTAssertEqual(written.lines.map(\.type), [.error, .default])
    }
}

private final class WrittenLines: @unchecked Sendable {
    private let lock = NSLock()
    private var written: [(type: OSLogType, line: String)] = []

    var lines: [(type: OSLogType, line: String)] {
        lock.withLock { written }
    }

    func append(_ type: OSLogType, _ line: String) {
        lock.withLock { written.append((type, line)) }
    }
}
