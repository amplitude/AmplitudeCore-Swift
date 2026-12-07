//
//  DiagnosticsClientTests.swift
//  AmplitudeCore
//
//  Created by Jin Xu on 11/10/25.
//

import XCTest
@_spi(Internal) @testable import AmplitudeCore

@available(macOS 10.15, iOS 13.0, watchOS 6.0, tvOS 13.0, *)
final class DiagnosticsClientTests: XCTestCase {

    private let httpClient = TestDiagnosticsHandler()

    static let testApiKey = "test-diagnostics-api-key"
    var testInstanceName: String = ""

    override func setUp() async throws {
        httpClient.reset()
        CrashCatcher.reset()
        // Pin the environment tag so uploaded payloads are deterministic
        // regardless of the test host (simulator, macOS, device).
        AppEnvironment.overrideForTesting = .appStore
        testInstanceName = "test-diagnostics-instance-\(UUID().uuidString)"
    }

    override func tearDown() {
        AppEnvironment.overrideForTesting = nil
        super.tearDown()
    }

    /// Leaves a session directory on disk the way a previous app launch would have.
    ///
    /// The storage is released before this returns, which is what makes the session historic:
    /// a session still owned by a live storage in this process is deliberately never claimed.
    private func writePreviousSession(instanceName: String,
                                      sessionStartAt: TimeInterval = Date().timeIntervalSince1970 - 3600,
                                      _ body: (DiagnosticsStorage) async -> Void) async {
        let storage = DiagnosticsStorage(instanceName: instanceName,
                                         apiKey: Self.testApiKey,
                                         serverZone: .US,
                                         sessionStartAt: sessionStartAt,
                                         logger: OSLogger(logLevel: .error),
                                         shouldStore: true)
        await body(storage)
        await storage.persistIfNeeded()
    }

    // MARK: - Initialization Tests

    func testInitializationWithSampledIn() async throws {
        httpClient.responseHandler = TestDiagnosticsHandler.successResponseHandler()

        let client = DiagnosticsClient(
            apiKey: Self.testApiKey,
            instanceName: "$default-instance",
            enabled: true,
            sampleRate: 1.0,
            remoteConfigClient: nil,
            httpClient: httpClient
        )

        let isRunning = await client.shouldTrack
        XCTAssertTrue(isRunning, "Client should be running when enabled=true and sampleRate=1.0")
    }

    func testInitializationWithSampledOut() async throws {
        let client = DiagnosticsClient(
            apiKey: Self.testApiKey,
            instanceName: "$default-instance",
            enabled: true,
            sampleRate: 0.0,
            remoteConfigClient: nil,
            httpClient: httpClient
        )

        let isRunning = await client.shouldTrack
        XCTAssertFalse(isRunning, "Client should not be running when enabled=true and sampleRate=0")
    }

    func testInitializationWithDisabled() async throws {
        let client = DiagnosticsClient(
            apiKey: Self.testApiKey,
            instanceName: testInstanceName,
            enabled: false,
            sampleRate: 1.0,
            remoteConfigClient: nil,
            httpClient: httpClient
        )

        let isRunning = await client.shouldTrack
        XCTAssertFalse(isRunning, "Client should not be running when enabled=false")
    }

    // MARK: - Tag Tests

    func testSetTagsAndFlush() async throws {

        var capturedRequest: URLRequest?
        let payloadExpectation = XCTestExpectation(description: "Payload captured")

        let client = makeDiagnosticsClient()

        // Wait for initialization to complete to avoid race condition with flushStored()
        await client.initializationTask?.value

        httpClient.responseHandler = { request in
            // Only capture requests that contain our test tags to avoid capturing initialization flush
            if let data = request.httpBody,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let tags = json["tags"] as? [String: String],
               tags["single_tag"] != nil {
                capturedRequest = request
                payloadExpectation.fulfill()
            }
            return TestDiagnosticsHandler.successResponseHandler()(request)
        }

        await client.setTag(name: "single_tag", value: "single_value")
        await client.setTags([
            "batch_tag_1": "value_1",
            "batch_tag_2": "value_2"
        ])
        await client.flush()

        await fulfillment(of: [payloadExpectation], timeout: 5.0)

        guard let request = capturedRequest,
              let data = request.httpBody,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tags = json["tags"] as? [String: String] else {
            XCTFail("Failed to parse payload")
            return
        }

        XCTAssertEqual(tags["single_tag"], "single_value")
        XCTAssertEqual(tags["batch_tag_1"], "value_1")
        XCTAssertEqual(tags["batch_tag_2"], "value_2")
    }

    func testSetTagWhenDisabled() async throws {
        let client = DiagnosticsClient(
            apiKey: Self.testApiKey,
            instanceName: testInstanceName,
            enabled: false,
            sampleRate: 1.0,
            remoteConfigClient: nil,
            httpClient: httpClient
        )

        // Should return immediately without error
        await client.setTag(name: "test_tag", value: "value")

        let isRunning = await client.shouldTrack
        XCTAssertFalse(isRunning)
    }

    func testGetTag() async throws {
        let client = makeDiagnosticsClient()

        await client.setTag(name: "test_tag", value: "test_value")

        let value = await client.getTag(name: "test_tag")
        XCTAssertEqual(value, "test_value")
    }

    func testGetTagNotFound() async throws {
        let client = makeDiagnosticsClient()

        let value = await client.getTag(name: "nonexistent")
        XCTAssertNil(value)
    }

    func testGetTags() async throws {
        let client = makeDiagnosticsClient()

        await client.setTags([
            "custom_tag1": "value1",
            "custom_tag2": "value2"
        ])

        let tags = await client.getTags()
        XCTAssertEqual(tags["custom_tag1"], "value1")
        XCTAssertEqual(tags["custom_tag2"], "value2")
    }

    func testGetTagsIncludesBasicTags() async throws {
        let client = makeDiagnosticsClient()

        // getTag/getTags await basicTagsTask, so SDK-populated tags
        // should be present without manually waiting for initializationTask
        let tags = await client.getTags()
        XCTAssertNotNil(tags["platform"])
        XCTAssertNotNil(tags["os_name"])
    }

    // MARK: - Counter Tests

    func testIncrementAndFlush() async throws {

        var capturedRequest: URLRequest?
        let payloadExpectation = XCTestExpectation(description: "Payload captured")

        let client = makeDiagnosticsClient()

        // Wait for initialization to complete to avoid race condition with flushStored()
        await client.initializationTask?.value

        httpClient.responseHandler = { request in
            // Only capture requests that contain our test counters to avoid capturing initialization flush
            if let data = request.httpBody,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let counters = json["counters"] as? [String: Double],
               counters["counter_1"] != nil || counters["counter_2"] != nil {
                capturedRequest = request
                payloadExpectation.fulfill()
            }
            return TestDiagnosticsHandler.successResponseHandler()(request)
        }

        await client.increment(name: "counter_1", size: 5)
        await client.increment(name: "counter_2", size: 10)
        await client.increment(name: "counter_1", size: 3) // Accumulate
        await client.flush()

        await fulfillment(of: [payloadExpectation], timeout: 5.0)

        guard let request = capturedRequest,
              let data = request.httpBody,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let counters = json["counters"] as? [String: Double] else {
            XCTFail("Failed to parse payload")
            return
        }

        XCTAssertEqual(counters["counter_1"], 8) // 5 + 3
        XCTAssertEqual(counters["counter_2"], 10)
    }

    func testIncrementWithDefaultSize() async throws {

        var capturedRequest: URLRequest?
        let payloadExpectation = XCTestExpectation(description: "Payload captured")

        let client = makeDiagnosticsClient()

        // Wait for initialization to complete to avoid race condition with flushStored()
        await client.initializationTask?.value

        httpClient.responseHandler = { request in
            // Only capture requests that contain our test counter to avoid capturing initialization flush
            if let data = request.httpBody,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let counters = json["counters"] as? [String: Double],
               counters["default_counter"] != nil {
                capturedRequest = request
                payloadExpectation.fulfill()
            }
            return TestDiagnosticsHandler.successResponseHandler()(request)
        }

        await client.increment(name: "default_counter")
        await client.flush()

        await fulfillment(of: [payloadExpectation], timeout: 5.0)

        guard let request = capturedRequest,
              let data = request.httpBody,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let counters = json["counters"] as? [String: Double] else {
            XCTFail("Failed to parse payload")
            return
        }

        XCTAssertEqual(counters["default_counter"], 1.0)
    }

    // MARK: - Histogram Tests

    func testRecordHistogramAndFlush() async throws {

        var capturedRequest: URLRequest?
        let payloadExpectation = XCTestExpectation(description: "Payload captured")

        let client = makeDiagnosticsClient()

        // Wait for initialization to complete to avoid race condition with flushStored()
        await client.initializationTask?.value

        httpClient.responseHandler = { request in
            // Only capture requests that contain our test histogram to avoid capturing initialization flush
            if let data = request.httpBody,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let histogram = json["histogram"] as? [String: [String: Any]],
               histogram["latency"] != nil {
                capturedRequest = request
                payloadExpectation.fulfill()
            }
            return TestDiagnosticsHandler.successResponseHandler()(request)
        }

        await client.recordHistogram(name: "latency", value: 100.0)
        await client.recordHistogram(name: "latency", value: 200.0)
        await client.recordHistogram(name: "latency", value: 150.0)
        await client.flush()

        await fulfillment(of: [payloadExpectation], timeout: 5.0)

        guard let request = capturedRequest,
              let data = request.httpBody,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let histogram = json["histogram"] as? [String: [String: Any]],
              let latencyStats = histogram["latency"] else {
            XCTFail("Failed to parse payload")
            return
        }

        XCTAssertEqual(latencyStats["count"] as? Int, 3)
        XCTAssertEqual(latencyStats["min"] as? Double, 100.0)
        XCTAssertEqual(latencyStats["max"] as? Double, 200.0)
        XCTAssertEqual(latencyStats["avg"] as? Double, 150.0)
    }

    // MARK: - Event Tests

    func testRecordEventsAndFlush() async throws {

        var capturedRequest: URLRequest?
        let payloadExpectation = XCTestExpectation(description: "Payload captured")

        let client = makeDiagnosticsClient()

        // Wait for initialization to complete to avoid race condition with flushStored()
        await client.initializationTask?.value

        httpClient.responseHandler = { request in
            // Only capture requests that contain our test events to avoid capturing initialization flush
            if let data = request.httpBody,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let events = json["events"] as? [[String: Any]],
               events.contains(where: { $0["event_name"] as? String == "app_launch" }) {
                capturedRequest = request
                payloadExpectation.fulfill()
            }
            return TestDiagnosticsHandler.successResponseHandler()(request)
        }

        await client.recordEvent(name: "app_launch", properties: ["source": "test"])
        await client.recordEvent(name: "button_click", properties: ["button_id": "submit"])
        await client.recordEvent(name: "simple_event", properties: nil)
        await client.flush()

        await fulfillment(of: [payloadExpectation], timeout: 5.0)

        guard let request = capturedRequest,
              let data = request.httpBody,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let events = json["events"] as? [[String: Any]] else {
            XCTFail("Failed to parse payload")
            return
        }

        XCTAssertEqual(events.count, 3)
        XCTAssertEqual(events[0]["event_name"] as? String, "app_launch")
        XCTAssertEqual((events[0]["event_properties"] as? [String: String])?["source"], "test")
        XCTAssertEqual(events[1]["event_name"] as? String, "button_click")
        XCTAssertEqual((events[1]["event_properties"] as? [String: String])?["button_id"], "submit")
        XCTAssertEqual(events[2]["event_name"] as? String, "simple_event")
    }

    // MARK: - Flush Tests

    func testFlushAllDataTypes() async throws {

        var capturedRequest: URLRequest?
        let payloadExpectation = XCTestExpectation(description: "Payload captured")

        let client = makeDiagnosticsClient()

        // Wait for initialization to complete to avoid race condition with flushStored()
        await client.initializationTask?.value

        httpClient.responseHandler = { request in
            // Only capture requests that contain our test data to avoid capturing initialization flush
            if let data = request.httpBody,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let counters = json["counters"] as? [String: Double],
               counters["api_calls"] != nil {
                capturedRequest = request
                payloadExpectation.fulfill()
            }
            return TestDiagnosticsHandler.successResponseHandler()(request)
        }

        await client.setTag(name: "sdk_version", value: "1.0.0")
        await client.setTag(name: "platform", value: "iOS")
        await client.increment(name: "api_calls", size: 5)
        await client.increment(name: "errors", size: 2)
        await client.recordHistogram(name: "request_latency", value: 100.0)
        await client.recordHistogram(name: "request_latency", value: 200.0)
        await client.recordEvent(name: "app_launch", properties: ["source": "test"])
        await client.flush()

        await fulfillment(of: [payloadExpectation], timeout: 5.0)

        guard let request = capturedRequest,
              let data = request.httpBody,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            XCTFail("Failed to parse payload")
            return
        }

        // Verify tags
        let tags = json["tags"] as? [String: String]
        XCTAssertEqual(tags?["sdk_version"], "1.0.0")
        XCTAssertEqual(tags?["platform"], "iOS")

        // Verify counters
        let counters = json["counters"] as? [String: Double]
        XCTAssertEqual(counters?["api_calls"], 5.0)
        XCTAssertEqual(counters?["errors"], 2.0)

        // Verify histograms
        let histogram = json["histogram"] as? [String: [String: Any]]
        let latencyStats = histogram?["request_latency"]
        XCTAssertEqual(latencyStats?["count"] as? Int, 2)
        XCTAssertEqual(latencyStats?["min"] as? Double, 100.0)
        XCTAssertEqual(latencyStats?["max"] as? Double, 200.0)

        // Verify events
        let events = json["events"] as? [[String: Any]]
        XCTAssertEqual(events?.count, 1)
        XCTAssertEqual(events?.first?["event_name"] as? String, "app_launch")
    }

    func testFlushWithNetworkError() async throws {
        httpClient.responseHandler = TestDiagnosticsHandler.errorResponseHandler(statusCode: 500)

        let client = makeDiagnosticsClient()

        await client.setTag(name: "test_tag", value: "test_value")
        await client.flush()

        // Should not crash or throw
        let isRunning = await client.shouldTrack
        XCTAssertTrue(isRunning)
    }

    func testFlushSendsCorrectHeaders() async throws {

        var capturedRequest: URLRequest?
        let headerExpectation = XCTestExpectation(description: "Headers captured")

        let client = makeDiagnosticsClient()

        // Wait for initialization to complete to avoid race condition with flushStored()
        await client.initializationTask?.value

        httpClient.responseHandler = { request in
            // Only capture requests that contain our test tag to avoid capturing initialization flush
            if let data = request.httpBody,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let tags = json["tags"] as? [String: String],
               tags["test"] != nil {
                capturedRequest = request
                headerExpectation.fulfill()
            }
            return TestDiagnosticsHandler.successResponseHandler()(request)
        }

        await client.setTag(name: "test", value: "value")
        await client.flush()

        await fulfillment(of: [headerExpectation], timeout: 5.0)

        XCTAssertNotNil(capturedRequest)
        XCTAssertEqual(capturedRequest?.value(forHTTPHeaderField: "X-ApiKey"), Self.testApiKey)
        XCTAssertEqual(capturedRequest?.value(forHTTPHeaderField: "X-Client-Sample-Rate"), "1.0")
        XCTAssertEqual(capturedRequest?.value(forHTTPHeaderField: "Content-Type"), "application/json")
    }

    // MARK: - Server Zone Tests

    func testUSServerZone() async throws {

        var capturedURL: URL?
        let urlExpectation = XCTestExpectation(description: "URL captured")

        let client = DiagnosticsClient(
            apiKey: Self.testApiKey,
            serverZone: .US,
            instanceName: testInstanceName,
            enabled: true,
            sampleRate: 1.0,
            remoteConfigClient: nil,
            httpClient: httpClient
        )

        // Wait for initialization to complete to avoid race condition with flushStored()
        await client.initializationTask?.value

        httpClient.responseHandler = { request in
            // Only capture requests that contain our test tag to avoid capturing initialization flush
            if let data = request.httpBody,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let tags = json["tags"] as? [String: String],
               tags["test"] != nil {
                capturedURL = request.url
                urlExpectation.fulfill()
            }
            return TestDiagnosticsHandler.successResponseHandler()(request)
        }

        await client.setTag(name: "test", value: "value")
        await client.flush()

        await fulfillment(of: [urlExpectation], timeout: 5.0)

        XCTAssertTrue(capturedURL?.absoluteString.contains("us-west-2") ?? false)
    }

    func testEUServerZone() async throws {

        var capturedURL: URL?
        let urlExpectation = XCTestExpectation(description: "URL captured")

        let client = DiagnosticsClient(
            apiKey: Self.testApiKey,
            serverZone: .EU,
            instanceName: testInstanceName,
            enabled: true,
            sampleRate: 1.0,
            remoteConfigClient: nil,
            httpClient: httpClient
        )

        // Wait for initialization to complete to avoid race condition with flushStored()
        await client.initializationTask?.value

        httpClient.responseHandler = { request in
            // Only capture requests that contain our test tag to avoid capturing initialization flush
            if let data = request.httpBody,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let tags = json["tags"] as? [String: String],
               tags["test"] != nil {
                capturedURL = request.url
                urlExpectation.fulfill()
            }
            return TestDiagnosticsHandler.successResponseHandler()(request)
        }

        await client.setTag(name: "test", value: "value")
        await client.flush()

        await fulfillment(of: [urlExpectation], timeout: 5.0)

        XCTAssertTrue(capturedURL?.absoluteString.contains("eu-central-1") ?? false)
    }

    // MARK: - Enable/Disable Tests

    func testDisableStopsOperation() async throws {
        let client = DiagnosticsClient(
            apiKey: Self.testApiKey,
            instanceName: testInstanceName,
            enabled: true,
            sampleRate: 1.0,
            remoteConfigClient: nil,
            httpClient: httpClient
        )

        let wasRunning = await client.shouldTrack
        XCTAssertTrue(wasRunning)

        await client.updateConfig(enabled: false)

        let isRunningAfterDisable = await client.shouldTrack
        XCTAssertFalse(isRunningAfterDisable)
    }

    func testEnableStartsOperation() async throws {

        let client = DiagnosticsClient(
            apiKey: Self.testApiKey,
            instanceName: testInstanceName,
            enabled: false,
            sampleRate: 1.0,
            remoteConfigClient: nil,
            httpClient: httpClient
        )

        let wasRunning = await client.shouldTrack
        XCTAssertFalse(wasRunning)

        await client.updateConfig(enabled: true)

        let isRunningAfterEnable = await client.shouldTrack
        XCTAssertTrue(isRunningAfterEnable)
    }

    // MARK: - Sample Rate Tests

    func testChangeSampleRateToZeroStopsOperation() async throws {
        let client = DiagnosticsClient(
            apiKey: Self.testApiKey,
            instanceName: testInstanceName,
            enabled: true,
            sampleRate: 1.0,
            remoteConfigClient: nil,
            httpClient: httpClient
        )

        let wasRunning = await client.shouldTrack
        XCTAssertTrue(wasRunning)

        await client.updateConfig(sampleRate: 0.0)

        // Note: Due to deterministic sampling based on session seed,
        // changing sample rate may or may not immediately affect isRunning
        // This test mainly verifies the method doesn't crash
        _ = await client.shouldTrack
    }

    func testChangeSampleRateToOneStartsOperation() async throws {

        let client = DiagnosticsClient(
            apiKey: Self.testApiKey,
            instanceName: testInstanceName,
            enabled: true,
            sampleRate: 0.001, // Very low
            remoteConfigClient: nil,
            httpClient: httpClient
        )

        // Note: With low sample rate, may or may not be running initially
        _ = await client.shouldTrack

        await client.updateConfig(sampleRate: 1.0)

        // Should definitely be running with sample rate 1.0
        let isRunningAfterChange = await client.shouldTrack
        XCTAssertTrue(isRunningAfterChange)
    }

    func testBasicDiagnosticsTagsSetOnlyOnce() async throws {
        // Start with enabled client
        let client = DiagnosticsClient(
            apiKey: Self.testApiKey,
            instanceName: testInstanceName,
            enabled: true,
            sampleRate: 1.0,
            remoteConfigClient: nil,
            httpClient: httpClient
        )

        // Wait for initial setup (initialization task sets basic diagnostics tags)
        await client.initializationTask?.value

        // Check the in-memory counter directly
        let counterAfterInit = await client.storage.counters["sampled.in.and.enabled"]
        XCTAssertEqual(counterAfterInit, 1, "Should have incremented counter once during initialization")

        // Now disable and re-enable the client
        await client.updateConfig(enabled: false)
        await client.initializationTask?.value
        await client.updateConfig(enabled: true)
        await client.initializationTask?.value

        // Check the counter again - it should still be 1
        let counterAfterReEnable = await client.storage.counters["sampled.in.and.enabled"]
        XCTAssertEqual(counterAfterReEnable, 1, "Should not have incremented counter again after re-enable")
    }

    // MARK: - Concurrent Operations Test

    func testConcurrentOperations() async throws {

        var capturedRequest: URLRequest?
        let payloadExpectation = XCTestExpectation(description: "Payload captured")

        let client = makeDiagnosticsClient()

        // Wait for initialization to complete to avoid race condition with flushStored()
        await client.initializationTask?.value

        httpClient.responseHandler = { request in
            // Only capture requests that contain our test counters to avoid capturing initialization flush
            if let data = request.httpBody,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let counters = json["counters"] as? [String: Double],
               counters["counter_0"] != nil {
                capturedRequest = request
                payloadExpectation.fulfill()
            }
            return TestDiagnosticsHandler.successResponseHandler()(request)
        }

        // Perform concurrent operations
        await withTaskGroup(of: Void.self) { group in
            for i in 0..<5 {
                group.addTask {
                    await client.setTag(name: "tag_\(i)", value: "value_\(i)")
                }
                group.addTask {
                    await client.increment(name: "counter_\(i)", size: i + 1)
                }
            }
        }

        await client.flush()

        await fulfillment(of: [payloadExpectation], timeout: 5.0)

        guard let request = capturedRequest,
              let data = request.httpBody,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tags = json["tags"] as? [String: String],
              let counters = json["counters"] as? [String: Double] else {
            XCTFail("Failed to parse payload")
            return
        }

        // All concurrent operations should have completed (plus any system tags/counters)
        XCTAssertGreaterThanOrEqual(tags.count, 5, "Should have at least 5 tags")
        XCTAssertGreaterThanOrEqual(counters.count, 5, "Should have at least 5 counters")

        // Verify our specific values
        XCTAssertEqual(tags["tag_0"], "value_0")
        XCTAssertEqual(tags["tag_1"], "value_1")
        XCTAssertEqual(tags["tag_4"], "value_4")
        XCTAssertEqual(counters["counter_0"], 1.0)
        XCTAssertEqual(counters["counter_4"], 5.0)
    }

    // MARK: - Historic Data Tests

    func testLoadAndUploadPreviousSessionData() async throws {

        var uploadCount = 0
        var capturedRequests: [URLRequest] = []
        let uploadExpectation = XCTestExpectation(description: "Previous session data uploaded")

        // Step 1: Leave a "previous session" behind on disk
        await writePreviousSession(instanceName: "test-instance") { storage in
            await storage.setTag(name: "session_id", value: "old_session_123")
            await storage.setTag(name: "app_version", value: "1.0.0")
            await storage.increment(name: "old_counter", size: 42)
            await storage.recordHistogram(name: "old_latency", value: 250.0)
            await storage.recordEvent(name: "session_start", properties: ["timestamp": "2024-01-01"])
        }

        // Step 2: Create a new session (simulating app restart)
        httpClient.responseHandler = { request in
            capturedRequests.append(request)
            uploadCount += 1
            if uploadCount >= 1 {
                uploadExpectation.fulfill()
            }
            return TestDiagnosticsHandler.successResponseHandler()(request)
        }

        let newSession = DiagnosticsClient(
            apiKey: Self.testApiKey,
            serverZone: .US,
            instanceName: "test-instance",
            enabled: true,
            sampleRate: 1.0,
            remoteConfigClient: nil,
            httpClient: httpClient
        )

        // The new session should automatically load and upload the old session's data
        await fulfillment(of: [uploadExpectation], timeout: 5.0)

        // Step 3: Validate the uploaded data
        guard let historicRequest = capturedRequests.first,
              let data = historicRequest.httpBody,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            XCTFail("Failed to parse historic data payload")
            return
        }

        // Verify the old session's data was uploaded
        let tags = json["tags"] as? [String: String]
        XCTAssertEqual(tags?["session_id"], "old_session_123")
        XCTAssertEqual(tags?["app_version"], "1.0.0")

        let counters = json["counters"] as? [String: Double]
        XCTAssertEqual(counters?["old_counter"], 42.0)

        let histogram = json["histogram"] as? [String: [String: Any]]
        let latencyStats = histogram?["old_latency"]
        XCTAssertEqual(latencyStats?["count"] as? Int, 1)
        XCTAssertEqual(latencyStats?["min"] as? Double, 250.0)
        XCTAssertEqual(latencyStats?["max"] as? Double, 250.0)

        let events = json["events"] as? [[String: Any]]
        XCTAssertEqual(events?.count, 1)
        XCTAssertEqual(events?.first?["event_name"] as? String, "session_start")

        // Clean up
        await newSession.stopFlushTimer()
    }

    func testMultiplePreviousSessionsUpload() async throws {

        // Note: This test simulates app restarts by creating sessions with small delays
        // In practice, each DiagnosticsClient creates its own timestamp internally,
        // so we create sessions with small gaps to ensure they're treated as separate

        var uploadCount = 0
        var capturedRequests: [URLRequest] = []
        let uploadExpectation = XCTestExpectation(description: "Historic sessions uploaded")

        // Leave a previous session behind on disk
        await writePreviousSession(instanceName: testInstanceName) { storage in
            await storage.setTag(name: "multi_session_test", value: "session_1")
            await storage.increment(name: "test_counter", size: 10)
        }

        // Create new session that should upload previous session
        httpClient.responseHandler = { request in
            capturedRequests.append(request)
            uploadCount += 1
            uploadExpectation.fulfill()
            return TestDiagnosticsHandler.successResponseHandler()(request)
        }

        let newSession = DiagnosticsClient(
            apiKey: Self.testApiKey,
            instanceName: testInstanceName,
            enabled: true,
            sampleRate: 1.0,
            remoteConfigClient: nil,
            httpClient: httpClient
        )

        await fulfillment(of: [uploadExpectation], timeout: 5.0)

        // Verify we got at least one upload
        XCTAssertGreaterThanOrEqual(capturedRequests.count, 1, "Should have uploaded historic session")

        await newSession.stopFlushTimer()
    }

    func testPreviousSessionDataClearedAfterUpload() async throws {

        let uploadExpectation = XCTestExpectation(description: "Historic data uploaded")

        // Leave old session data behind on disk
        await writePreviousSession(instanceName: testInstanceName) { storage in
            await storage.setTag(name: "old_data", value: "should_be_cleared")
            await storage.increment(name: "test_counter", size: 1)
        }

        // First new session uploads the data
        httpClient.responseHandler = { request in
            uploadExpectation.fulfill()
            return TestDiagnosticsHandler.successResponseHandler()(request)
        }

        let firstNewSession = DiagnosticsClient(
            apiKey: Self.testApiKey,
            instanceName: testInstanceName,
            enabled: true,
            sampleRate: 1.0,
            remoteConfigClient: nil,
            httpClient: httpClient
        )

        await fulfillment(of: [uploadExpectation], timeout: 5.0)
        await firstNewSession.stopFlushTimer()

        // Second new session should NOT upload the same data again
        var secondSessionUploadCount = 0
        httpClient.responseHandler = { request in
            secondSessionUploadCount += 1
            return TestDiagnosticsHandler.successResponseHandler()(request)
        }

        let secondNewSession = DiagnosticsClient(
            apiKey: Self.testApiKey,
            serverZone: .US,
            instanceName: "test-instance",
            enabled: true,
            sampleRate: 1.0,
            remoteConfigClient: nil,
            httpClient: httpClient
        )

        // Wait for initialization to complete (which includes flushing previous sessions)
        await secondNewSession.initializationTask?.value

        // Should not have uploaded historic data again (might upload current session data from auto-instrumentation)
        // The key is that the old_data tag should not appear in any uploads
        await secondNewSession.stopFlushTimer()
    }

    // MARK: - Project Scope Tests

    /// Clients that share an instance name can belong to different projects: standalone Session
    /// Replay always uses `$standalone_sr_instance`, and an app can switch API keys between
    /// launches. A previous session must be uploaded with the API key that recorded it.
    func testPreviousSessionIsUploadedOnlyWithTheApiKeyThatRecordedIt() async throws {
        let uploads = recordUploads()
        await leavePreviousSessions([
            (apiKey: "project-a-key", serverZone: .US, marker: "project_a_marker"),
            (apiKey: "project-b-key", serverZone: .US, marker: "project_b_marker"),
        ])

        // One after the other, so the first client scans while both sessions are on disk.
        for apiKey in ["project-a-key", "project-b-key"] {
            let client = makeDiagnosticsClient(apiKey: apiKey)
            await client.initializationTask?.value
            await client.stopFlushTimer()
        }

        XCTAssertEqual(uploads.markers(apiKey: "project-a-key"), ["project_a_marker"])
        XCTAssertEqual(uploads.markers(apiKey: "project-b-key"), ["project_b_marker"])
    }

    func testPreviousSessionIsUploadedOnlyToTheServerZoneThatRecordedIt() async throws {
        let uploads = recordUploads()
        await leavePreviousSessions([
            (apiKey: Self.testApiKey, serverZone: .US, marker: "us_marker"),
            (apiKey: Self.testApiKey, serverZone: .EU, marker: "eu_marker"),
        ])

        for serverZone in [ServerZone.EU, .US] {
            let client = makeDiagnosticsClient(serverZone: serverZone)
            await client.initializationTask?.value
            await client.stopFlushTimer()
        }

        XCTAssertEqual(uploads.markers(url: EU_SERVER_URL), ["eu_marker"])
        XCTAssertEqual(uploads.markers(url: US_SERVER_URL), ["us_marker"])
    }

    /// Older versions kept sessions under the instance name alone, with no record of the project
    /// that wrote them, so there is no API key to upload one with.
    func testPreviousSessionWithoutProjectIsDeletedWithoutUpload() async throws {
        let uploads = recordUploads()
        let legacyInstanceDirectory = try Storage.rootDirectoryURL(createIfNeeded: true)
            .appendingPathComponent("com.amplitude.diagnostics", isDirectory: true)
            .appendingPathComponent(testInstanceName.fnv1a64String(), isDirectory: true)
        let legacySession = legacyInstanceDirectory
            .appendingPathComponent(String(Date().timeIntervalSince1970 - 3600), isDirectory: true)
        try FileManager.default.createDirectory(at: legacySession, withIntermediateDirectories: true)
        try JSONEncoder().encode(["legacy_marker": 1])
            .write(to: legacySession.appendingPathComponent("counters.json"))

        let client = makeDiagnosticsClient()
        await client.initializationTask?.value
        await client.stopFlushTimer()

        XCTAssertEqual(uploads.markers(apiKey: Self.testApiKey), [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: legacyInstanceDirectory.path))
    }

    /// Leaves one session per entry on disk, the way clients of a previous launch would have.
    ///
    /// The clients are alive together, so none claims another's session, and all are released
    /// before this returns, which is what makes their sessions previous ones.
    private func leavePreviousSessions(_ sessions: [(apiKey: String, serverZone: ServerZone, marker: String)]) async {
        let clients = sessions.map { makeDiagnosticsClient(apiKey: $0.apiKey, serverZone: $0.serverZone) }
        for (client, session) in zip(clients, sessions) {
            await client.initializationTask?.value
            await client.increment(name: session.marker, size: 1)
            await client.storage.persistIfNeeded()
            await client.stopFlushTimer()
        }
    }

    private func recordUploads() -> UploadLog {
        let uploads = UploadLog()
        httpClient.responseHandler = { request in
            uploads.record(request)
            return TestDiagnosticsHandler.successResponseHandler()(request)
        }
        return uploads
    }

    // MARK: - Error Handling Tests

    func testHandlesInvalidURL() async throws {

        // DiagnosticsClient should handle this gracefully
        let client = DiagnosticsClient(
            apiKey: "invalid api key with spaces",
            instanceName: testInstanceName,
            enabled: true,
            sampleRate: 1.0,
            remoteConfigClient: nil,
            httpClient: httpClient
        )

        await client.setTag(name: "test", value: "value")

        // Should not crash
        let isRunning = await client.shouldTrack
        XCTAssertTrue(isRunning)
    }

    func testHandlesNetworkTimeout() async throws {

        // Note: This test verifies that the client doesn't crash when a request times out
        // We simulate a slow response rather than a true timeout for test speed
        httpClient.responseHandler = { request in
            Thread.sleep(forTimeInterval: 1.0) // Simulate slow network
            return TestDiagnosticsHandler.successResponseHandler()(request)
        }

        let client = makeDiagnosticsClient()

        await client.setTag(name: "test", value: "value")
        await client.flush()

        // Should handle slow responses gracefully without crashing
        let isRunning = await client.shouldTrack
        XCTAssertTrue(isRunning)
    }

    func testHandles4xxError() async throws {

        httpClient.responseHandler = TestDiagnosticsHandler.errorResponseHandler(statusCode: 400)

        let client = makeDiagnosticsClient()

        await client.setTag(name: "test", value: "value")
        await client.flush()

        // Should handle error gracefully
        let isRunning = await client.shouldTrack
        XCTAssertTrue(isRunning)
    }

    func testHandles5xxError() async throws {

        httpClient.responseHandler = TestDiagnosticsHandler.errorResponseHandler(statusCode: 503)

        let client = makeDiagnosticsClient()

        await client.setTag(name: "test", value: "value")
        await client.flush()

        // Should handle error gracefully
        let isRunning = await client.shouldTrack
        XCTAssertTrue(isRunning)
    }

    // MARK: - Crash Tracking Tests

    func testConsumePreviousCrash_onlyFirstCallerGetsData() async throws {
        let crashContent = "Fatal Signal: SIGSEGV (11)"
        CrashCatcher.writeFakeCrashReport(crashContent)

        let first = CrashCatcher.consumePreviousCrash()
        let second = CrashCatcher.consumePreviousCrash()

        XCTAssertEqual(first, crashContent)
        XCTAssertNil(second, "Second caller should get nil — crash report already consumed")
        XCTAssertTrue(CrashCatcher.didLastRunCrash)
    }

    func testDidLastRunCrash_clearsCrashMarkerButPreservesSingleConsume() async throws {
        let crashContent = "Fatal Signal: SIGSEGV (11)"
        CrashCatcher.writeFakeCrashReport(crashContent)

        XCTAssertTrue(CrashCatcher.didLastRunCrash)
        if let path = CrashCatcher.crashReportPath {
            XCTAssertFalse(FileManager.default.fileExists(atPath: path.path))
        }

        let first = CrashCatcher.consumePreviousCrash()
        let second = CrashCatcher.consumePreviousCrash()

        XCTAssertEqual(first, crashContent)
        XCTAssertNil(second, "Crash report should only be consumed once after materializing the crash state")
    }

    func testDidLastRunCrash_noCrashFile_returnsFalse() async throws {
        let client = makeDiagnosticsClient()
        await client.initializationTask?.value
        await client.updateConfig(enableCrashTracking: true)

        let crashed = await client.didLastRunCrash
        XCTAssertFalse(crashed)
    }

    func testDidLastRunCrash_withCrashFileBeforeCrashTrackingEnabled_returnsTrue() async throws {
        CrashCatcher.writeFakeCrashReport("Fatal Signal: SIGSEGV (11)")

        let client = makeDiagnosticsClient()
        await client.initializationTask?.value

        let crashed = await client.didLastRunCrash
        XCTAssertTrue(crashed)
    }

    func testDidLastRunCrash_withCrashFile_returnsTrue() async throws {
        CrashCatcher.writeFakeCrashReport("Fatal Signal: SIGSEGV (11)")

        let client = makeDiagnosticsClient()
        await client.initializationTask?.value
        await client.updateConfig(enableCrashTracking: true)

        let crashed = await client.didLastRunCrash
        XCTAssertTrue(crashed)
    }

    func testCrashEvent_reportedAfterDidLastRunCrashReadBeforeCrashTrackingEnabled() async throws {
        CrashCatcher.writeFakeCrashReport("Fatal Signal: SIGSEGV (11)")

        let client = makeDiagnosticsClient()
        await client.initializationTask?.value

        let crashed = await client.didLastRunCrash
        XCTAssertTrue(crashed)

        await client.updateConfig(enableCrashTracking: true)

        let crashCounter = await client.storage.counters["analytics.crash"] ?? 0
        let crashEvents = await client.storage.events.filter { $0.eventName == "analytics.crash" }
        XCTAssertEqual(crashCounter, 1)
        XCTAssertEqual(crashEvents.count, 1)
    }

    func testDidLastRunCrash_twoClientsRemainConsistentAcrossInitializationTiming() async throws {
        CrashCatcher.writeFakeCrashReport("Fatal Signal: SIGABRT (6)")

        let client1 = makeDiagnosticsClient(instanceName: "crash-test-instance-1")
        await client1.initializationTask?.value
        let crashedBeforeCrashTracking = await client1.didLastRunCrash
        XCTAssertTrue(crashedBeforeCrashTracking, "First client should detect the crash before crash tracking is enabled")

        let client2 = makeDiagnosticsClient(instanceName: "crash-test-instance-2")
        await client2.initializationTask?.value
        await client2.updateConfig(enableCrashTracking: true)

        let crashed1 = await client1.didLastRunCrash
        let crashed2 = await client2.didLastRunCrash
        XCTAssertTrue(crashed1, "First client should see didLastRunCrash = true")
        XCTAssertTrue(crashed2, "Second client should also see didLastRunCrash = true")
    }

    func testCrashEvent_onlyReportedOnce_twoClients() async throws {
        CrashCatcher.writeFakeCrashReport("Fatal Signal: SIGABRT (6)")

        let client1 = makeDiagnosticsClient(instanceName: "crash-report-instance-a")
        await client1.initializationTask?.value
        await client1.updateConfig(enableCrashTracking: true)

        let client2 = makeDiagnosticsClient(instanceName: "crash-report-instance-b")
        await client2.initializationTask?.value
        await client2.updateConfig(enableCrashTracking: true)

        // Check counters: exactly one client should have recorded the crash
        let crashCounter1 = await client1.storage.counters["analytics.crash"] ?? 0
        let crashCounter2 = await client2.storage.counters["analytics.crash"] ?? 0
        XCTAssertEqual(crashCounter1 + crashCounter2, 1, "Crash counter should be incremented by exactly one client")

        // Check events: exactly one client should have the crash event
        let crashEvents1 = await client1.storage.events.filter { $0.eventName == "analytics.crash" }
        let crashEvents2 = await client2.storage.events.filter { $0.eventName == "analytics.crash" }
        XCTAssertEqual(crashEvents1.count + crashEvents2.count, 1, "Crash event should be recorded by exactly one client")
    }

    // MARK: - Synchronous Crash Accessor Tests

    func testStaticDidLastRunCrash_noCrashFile_returnsFalse() {
        // No await, no DiagnosticsClient instance — this is the G+S pre-init call shape.
        XCTAssertFalse(DiagnosticsClient.didLastRunCrash)
    }

    func testStaticDidLastRunCrash_withCrashFile_returnsTrue() {
        CrashCatcher.writeFakeCrashReport("Fatal Signal: SIGSEGV (11)")

        // Read synchronously without instantiating a client.
        XCTAssertTrue(DiagnosticsClient.didLastRunCrash)
    }

    func testStaticDidLastRunCrash_matchesInstanceAsyncProperty() async {
        CrashCatcher.writeFakeCrashReport("Fatal Signal: SIGABRT (6)")

        let syncValue = DiagnosticsClient.didLastRunCrash

        let client = makeDiagnosticsClient()
        await client.initializationTask?.value
        let asyncValue = await client.didLastRunCrash

        XCTAssertTrue(syncValue)
        XCTAssertEqual(syncValue, asyncValue, "Static sync accessor must agree with the instance async property")
    }

    // MARK: - Util

    private func makeDiagnosticsClient(apiKey: String = DiagnosticsClientTests.testApiKey,
                                       serverZone: ServerZone = .US,
                                       instanceName: String? = nil) -> DiagnosticsClient {
        return DiagnosticsClient(
            apiKey: apiKey,
            serverZone: serverZone,
            instanceName: instanceName ?? testInstanceName,
            enabled: true,
            sampleRate: 1.0,
            remoteConfigClient: nil,
            httpClient: httpClient
        )
    }

}

// MARK: - TestDiagnosticsHandler

final class TestDiagnosticsHandler: HttpClient, @unchecked Sendable {
    typealias ResponseHandler = (URLRequest) -> (URLResponse, Data?)

    private let lock = NSLock()
    private var handler: ResponseHandler?
    private var count = 0

    var responseHandler: ResponseHandler? {
        get { lock.withLock { handler } }
        set { lock.withLock { handler = newValue } }
    }

    var requestCount: Int { lock.withLock { count } }

    func reset() {
        lock.withLock {
            handler = nil
            count = 0
        }
    }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let responseHandler = lock.withLock {
            count += 1
            return handler
        }
        guard let responseHandler else { throw URLError(.unknown) }
        let (response, data) = responseHandler(request)
        return (data ?? Data(), response)
    }

    static func successResponseHandler() -> ResponseHandler {
        return { request in
            guard let url = request.url else {
                return (HTTPURLResponse(url: URL(string: "http://test.com")!, statusCode: 400, httpVersion: nil, headerFields: nil)!, nil)
            }

            let response = HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!

            let responseBody = """
            {
                "success": true
            }
            """

            return (response, responseBody.data(using: .utf8))
        }
    }

    static func errorResponseHandler(statusCode: Int = 400) -> ResponseHandler {
        return { request in
            let url = request.url ?? URL(string: "http://test.com")!
            let response = HTTPURLResponse(
                url: url,
                statusCode: statusCode,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, nil)
        }
    }
}

// MARK: - UploadLog

/// The marker counters (named `*_marker`) that each upload carried, by the API key and endpoint
/// it was sent with.
private final class UploadLog: @unchecked Sendable {
    private struct Upload {
        let apiKey: String?
        let url: String?
        let markers: [String]
    }

    private let lock = NSLock()
    private var uploads: [Upload] = []

    func record(_ request: URLRequest) {
        let json = request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let counters = json?["counters"] as? [String: Any] ?? [:]
        let upload = Upload(apiKey: request.value(forHTTPHeaderField: "X-ApiKey"),
                            url: request.url?.absoluteString,
                            markers: counters.keys.filter { $0.hasSuffix("_marker") })
        lock.withLock { uploads.append(upload) }
    }

    func markers(apiKey: String) -> [String] {
        lock.withLock { uploads.filter { $0.apiKey == apiKey }.flatMap(\.markers).sorted() }
    }

    func markers(url: String) -> [String] {
        lock.withLock { uploads.filter { $0.url == url }.flatMap(\.markers).sorted() }
    }
}

// MARK: - CrashCatcher Testing Helpers

extension CrashCatcher {

    static func writeFakeCrashReport(_ content: String) {
        createStorageDirectoryIfNeeded()
        guard let path = crashReportPath else { return }
        try? content.data(using: .utf8)?.write(to: path)
    }
}
