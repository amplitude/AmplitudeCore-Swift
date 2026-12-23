//
//  CoreDiagnosticsTests.swift
//  AmplitudeCore
//

import XCTest

@_spi(Internal) @testable import AmplitudeCore

@available(macOS 10.15, iOS 13.0, watchOS 6.0, tvOS 13.0, *)
final class CoreDiagnosticsTests: XCTestCase {

    func testFireAndForgetRecordsRunAtUtilityPriority() async {
        let recorded = expectation(description: "all records arrive")
        recorded.expectedFulfillmentCount = 3
        let diagnostics = PriorityRecordingDiagnostics { recorded.fulfill() }

        recordAll(diagnostics)

        await fulfillment(of: [recorded], timeout: 10)
        let priorities = await diagnostics.priorities
        XCTAssertEqual(priorities, ["increment": .utility, "histogram": .utility, "event": .utility])
    }

    /// Not async, so these calls resolve to the fire-and-forget overloads.
    private func recordAll(_ diagnostics: PriorityRecordingDiagnostics) {
        diagnostics.increment(name: "counter")
        diagnostics.recordHistogram(name: "histogram", value: 1)
        diagnostics.recordEvent(name: "event")
    }
}

@available(macOS 10.15, iOS 13.0, watchOS 6.0, tvOS 13.0, *)
private actor PriorityRecordingDiagnostics: CoreDiagnostics {
    private(set) var priorities: [String: TaskPriority] = [:]
    private let onRecord: @Sendable () -> Void

    init(onRecord: @escaping @Sendable () -> Void) {
        self.onRecord = onRecord
    }

    private func record(_ call: String) {
        priorities[call] = Task.currentPriority
        onRecord()
    }

    func increment(name: String, size: Int) async { record("increment") }
    func recordHistogram(name: String, value: Double) async { record("histogram") }
    func recordEvent(name: String, properties: [String: any Sendable]?) async { record("event") }

    func setTag(name: String, value: String) async {}
    func setTags(_ tags: [String: String]) async {}
    func getTag(name: String) async -> String? { nil }
    func getTags() async -> [String: String] { [:] }
    func flush() async {}
    var didLastRunCrash: Bool { false }
}
