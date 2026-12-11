//
//  DiagnosticsClient.swift
//  AmplitudeCore
//
//  Created by Jin Xu on 10/22/25.
//

import Foundation

let US_SERVER_URL = "https://diagnostics.prod.us-west-2.amplitude.com/v1/capture"
let EU_SERVER_URL = "https://diagnostics.prod.eu-central-1.amplitude.com/v1/capture"

@usableFromInline let DEFAULT_SAMPLE_RATE: Double = 0
@usableFromInline let DEFAULT_FLUSH_INTERVAL: UInt64 = 300

@_spi(Internal)
@available(macOS 10.15, iOS 13.0, watchOS 6.0, tvOS 13.0, *)
public actor DiagnosticsClient: CoreDiagnostics {

    public typealias StateCallback = @Sendable () -> Void

    private let apiKey: String
    private let logger: CoreLogger
    let storage: DiagnosticsStorage
    private let httpClient: any HttpClient
    private let serverUrl: String
    private let startTimestamp: TimeInterval
    private let flushIntervalNanoSec: UInt64
    private(set) var shouldTrack: Bool
    private var enableCrashTracking: Bool = false

    private var remoteConfigClient: RemoteConfigClient?

    private var enabled: Bool
    private var sampleRate: Double
    private nonisolated(unsafe) var remoteConfigSubscription: Sendable?

    private var didSetBasicTags: Bool = false
    private var didRecordSampledIn: Bool = false
    private var didRegisterCrashTracking: Bool = false
    private var didFlushPreviousSession = false

    var flushTask: Task<Void, Never>?
    private nonisolated(unsafe) var basicTagsTask: Task<Void, Never>?

    private(set) nonisolated(unsafe) var initializationTask: Task<Void, Never>?

    public init(apiKey: String,
                serverZone: ServerZone = .US,
                instanceName: String,
                logger: CoreLogger = OSLogger(logLevel: .error),
                enabled: Bool = true,
                sampleRate: Double = DEFAULT_SAMPLE_RATE,
                crashCaptureEnabled: Bool = false, // unused, but removal is a breaking change.
                remoteConfigClient: RemoteConfigClient?,
                flushIntervalNanoSec: UInt64 = DEFAULT_FLUSH_INTERVAL * NSEC_PER_SEC,
                urlSessionConfiguration: URLSessionConfiguration = .ephemeral) {
        self.init(apiKey: apiKey,
                  serverZone: serverZone,
                  instanceName: instanceName,
                  logger: logger,
                  enabled: enabled,
                  sampleRate: sampleRate,
                  crashCaptureEnabled: crashCaptureEnabled,
                  remoteConfigClient: remoteConfigClient,
                  flushIntervalNanoSec: flushIntervalNanoSec,
                  httpClient: URLSessionHttpClient(session: URLSession(configuration: urlSessionConfiguration)))
    }

    public init(apiKey: String,
                serverZone: ServerZone = .US,
                instanceName: String,
                logger: CoreLogger = OSLogger(logLevel: .error),
                enabled: Bool = true,
                sampleRate: Double = DEFAULT_SAMPLE_RATE,
                crashCaptureEnabled: Bool = false, // unused, but removal is a breaking change.
                remoteConfigClient: RemoteConfigClient?,
                flushIntervalNanoSec: UInt64 = DEFAULT_FLUSH_INTERVAL * NSEC_PER_SEC,
                httpClient: any HttpClient) {
        let startTimestamp = Date().timeIntervalSince1970
        self.apiKey = apiKey
        self.logger = logger
        self.startTimestamp = startTimestamp
        self.flushIntervalNanoSec = flushIntervalNanoSec
        self.serverUrl = serverZone == .EU ? EU_SERVER_URL : US_SERVER_URL
        self.httpClient = httpClient

        self.enabled = enabled
        let clampedSampleRate = max(0.0, min(1.0, sampleRate))
        self.sampleRate = clampedSampleRate
        let shouldTrack = enabled && Sample.isInSample(seed: String(startTimestamp), sampleRate: clampedSampleRate)
        self.shouldTrack = shouldTrack

        self.storage = DiagnosticsStorage(instanceName: instanceName,
                                          sessionStartAt: startTimestamp,
                                          logger: logger,
                                          shouldStore: shouldTrack)

        self.remoteConfigClient = remoteConfigClient
        remoteConfigSubscription = remoteConfigClient?.subscribe(key: Constants.RemoteConfig.Key.diagnostics) { [weak self] config, _, _ in
            guard let config else { return }

            Task {
                let enabled = config["enabled"] as? Bool
                let sampleRate = config["sampleRate"] as? Double

                var enableCrashTracking: Bool? = nil
                if let availabilities = config["availabilities"] as? [String: String],
                   let availableFrom = availabilities["CrashTracking"],
                   let available = try? AmplitudeContext.coreLibraryVersion.isGreaterThanOrEqualToVersion(availableFrom) {
                    enableCrashTracking = available
                }

                await self?.updateConfig(enabled: enabled, sampleRate: sampleRate, enableCrashTracking: enableCrashTracking)
            }
        }

        basicTagsTask = Task {
            await self.setupBasicDiagnosticsTags()
        }

        initializationTask = Task {
            await self.initializeTasksIfNeeded()
        }
    }

    public var didLastRunCrash: Bool {
        get async {
            return CrashCatcher.didLastRunCrash
        }
    }

    /// Synchronously reports whether the previous app run ended in a crash.
    ///
    /// Unlike the async instance property, this needs **no initialized client and no `await`**:
    /// it reads a lock-guarded static that self-materializes from disk. Use it to gate setup
    /// that must run *before* any Amplitude SDK is initialized (e.g. closing open guides/surveys
    /// after a prior crash). As a `static` member of an `actor` it is not actor-isolated, so it
    /// is safe to read from any synchronous context.
    public static var didLastRunCrash: Bool {
        CrashCatcher.didLastRunCrash
    }

    public func setTag(name: String, value: String) async {
        await storage.setTag(name: name, value: value)
    }

    public func setTags(_ tags: [String: String]) async {
        await storage.setTags(tags)
    }

    public func getTag(name: String) async -> String? {
        await basicTagsTask?.value
        return await storage.getTag(name: name)
    }

    public func getTags() async -> [String: String] {
        await basicTagsTask?.value
        return await storage.getTags()
    }

    public func increment(name: String, size: Int) async {
        await storage.increment(name: name, size: size)
        startFlushTimerIfNeeded()
    }

    public func recordHistogram(name: String, value: Double) async {
        await storage.recordHistogram(name: name, value: value)
        startFlushTimerIfNeeded()
    }

    public func recordEvent(name: String, properties: [String: any Sendable]? = nil) async {
        await storage.recordEvent(name: name, properties: properties)
        startFlushTimerIfNeeded()
    }

    public func flush() async {
        // Ensure the basic tags (device, environment, …) have landed in storage
        // before dumping, so early flushes never upload untagged snapshots.
        await basicTagsTask?.value
        guard shouldTrack, let snapshot = await storage.dumpAndClearCurrentSession() else { return }
        await uploadSnapshot(snapshot)
    }

    func uploadSnapshot(_ snapshot: DiagnosticsSnapshot) async {
        let histogramResults = snapshot.histograms.mapValues {
            let avg = $0.count > 0 ? $0.sum / Double($0.count) : 0.0
            return HistogramResult(count: $0.count, min: $0.min, max: $0.max, avg: avg)
        }
        let payload = DiagnosticsPayload(tags: snapshot.tags,
                                         counters: snapshot.counters,
                                         histogram: histogramResults,
                                         events: snapshot.events.map(Self.removingCrashImagePaths))

        guard let url = URL(string: self.serverUrl) else {
            self.logger.error(message: "DiagnosticsClient: Invalid server URL")
            return
        }

        var request = HttpUtil.makeJsonRequest(url: url)
        request.httpMethod = "POST"

        let bodyData: Data
        do {
            bodyData = try JSONEncoder().encode(payload)
        } catch {
            logger.error(message: "DiagnosticsClient: Failed to encode payload: \(error.sanitizedDescription)")
            return
        }
        request.httpBody = bodyData
        logger.debug(message: "DiagnosticsClient: Encoded payload (\(bodyData.count) bytes, "
                     + "tags=\(payload.tags.count), counters=\(payload.counters.count), "
                     + "histograms=\(payload.histogram.count), events=\(payload.events.count))")

        request.setValue(self.apiKey, forHTTPHeaderField: "X-ApiKey")
        request.setValue(String(describing: self.sampleRate), forHTTPHeaderField: "X-Client-Sample-Rate")

        do {
            let (data, response) = try await httpClient.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                logger.error(message: "DiagnosticsClient: Expected an HTTP response")
                return
            }
            guard httpResponse.statusCode >= 200 && httpResponse.statusCode < 300 else {
                // A proxy can put arbitrary text in both the response body and the Content-Type header.
                let mime = httpResponse.mimeType?.lowercased() ?? ""
                let format = ["application/json", "text/html", "text/plain"].contains(mime) ? mime : "other"
                logger.error(message: "DiagnosticsClient: Failed to upload diagnostics: HTTP \(httpResponse.statusCode) "
                             + "(sent \(bodyData.count) bytes, received \(data.count) bytes, \(format))")
                return
            }
            self.logger.debug(message: "DiagnosticsClient: Uploaded diagnostics")
        } catch {
            logger.error(message: "DiagnosticsClient: Failed to upload diagnostics: \(error.sanitizedDescription)")
        }
    }

    func updateConfig(enabled: Bool? = nil, sampleRate: Double? = nil, enableCrashTracking: Bool? = nil) async {
        if let enabled {
            self.enabled = enabled
        }
        if let sampleRate {
            let clampedRate = max(0.0, min(1.0, sampleRate))
            self.sampleRate = clampedRate
        }
        if let enableCrashTracking {
            self.enableCrashTracking = enableCrashTracking
        }

        shouldTrack = self.enabled && Sample.isInSample(seed: String(self.startTimestamp), sampleRate: self.sampleRate)
        await storage.setShouldStore(shouldTrack)
        if !shouldTrack {
            stopFlushTimer()
        } else if await storage.didChanged {
            startFlushTimerIfNeeded()
        }
        await self.initializeTasksIfNeeded()
    }

    func initializeTasksIfNeeded() async {
        async let previous: () = self.flushPreviousSessions()
        async let sampledIn: () = self.recordSampledInIfNeeded()
        async let crashCatch: () = self.setupCrashCatch()

        _ = await (previous, sampledIn, crashCatch, basicTagsTask?.value)
    }

    deinit {
        if let remoteConfigSubscription {
            remoteConfigClient?.unsubscribe(remoteConfigSubscription)
        }
        
        initializationTask?.cancel()
        flushTask?.cancel()
    }

    // MARK: - Flush Timer
    func startFlushTimerIfNeeded() {
        guard shouldTrack, flushTask == nil else { return }

        let flushInterval = self.flushIntervalNanoSec
        flushTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: flushInterval)
            guard !Task.isCancelled, let self else { return }
            await self.markFlushTimerFinished()
            await self.flush()
        }
    }

    func stopFlushTimer() {
        flushTask?.cancel()
        flushTask = nil
    }

    func waitForPendingFlushTask() async throws {
        await flushTask?.value
    }

    private func markFlushTimerFinished() {
        flushTask = nil
    }

    // MARK: - Initialization Tasks

    func flushPreviousSessions() async {
        guard enabled, !didFlushPreviousSession else { return }
        didFlushPreviousSession = true

        let historicSnapshots = await storage.loadAndClearPreviousSessions()

        await withTaskGroup(of: Void.self) { group in
            for snapshot in historicSnapshots {
                group.addTask {
                    await self.uploadSnapshot(snapshot)
                }
            }
        }
    }

    private func recordSampledInIfNeeded() async {
        guard shouldTrack, !didRecordSampledIn else { return }
        didRecordSampledIn = true
        await increment(name: "sampled.in.and.enabled")
    }

    private func setupBasicDiagnosticsTags() async {
        guard !didSetBasicTags else { return }
        didSetBasicTags = true

        var staticContext = [String: String]()

        let info = Bundle.main.infoDictionary
        staticContext["version_name"] = info?["CFBundleShortVersionString"] as? String ?? ""

        let device = await CoreDevice.current
        staticContext["device_manufacturer"] = await device.manufacturer
        staticContext["device_model"] = await device.model
        staticContext["os_name"] = await device.os_name
        staticContext["os_version"] = await device.os_version
        staticContext["platform"] = await device.platform
        // Distribution channel (best-effort heuristics, observability) and
        // release-build flag (deterministic), so aggregates can be filtered to
        // production traffic. Once the tags prove reliable in the field,
        // sampling will be gated on release builds (SDKI-14). Named "app.*" to
        // stay clear of the org-wide "environment" (deploy env) tag key.
        staticContext["app.environment"] = AppEnvironment.current.rawValue
        staticContext["app.release"] = AppEnvironment.isReleaseBuild ? "true" : "false"

        staticContext["sdk.\(AmplitudeContext.coreLibraryName).version"] = AmplitudeContext.coreLibraryVersion

        await self.setTags(staticContext)
    }

    private func setupCrashCatch() async {
        // We intentionally use `sampleRate > 0` instead of `shouldTrack` here.
        // Crashes are captured during one session but can only be reported in the next session.
        // Using `shouldTrack` would require both consecutive sessions to be sampled in,
        // significantly reducing crash coverage (e.g., 1% with a 0.1 sample rate).
        // By checking `sampleRate > 0`, we capture crashes whenever the feature is enabled,
        // and reporting depends only on the next session being sampled in (~10% with 0.1 rate).
        guard enabled, sampleRate > 0, enableCrashTracking, !didRegisterCrashTracking else { return }
        didRegisterCrashTracking = true

        CrashCatcher.register()

        if let crash = CrashCatcher.consumePreviousCrash() {
            await increment(name: Self.crashEventName)
            let eventProperties = [Self.crashReportProperty: crash]
            await recordEvent(name: Self.crashEventName, properties: eventProperties)
        }
    }

    private static let crashEventName = "analytics.crash"
    private static let crashReportProperty = "report"

    /// Older versions wrote full image paths into crash reports. A report can reach an upload from an older
    /// version's crash file or from a crash event it persisted, so the paths are removed here.
    static func removingCrashImagePaths(_ event: DiagnosticsEvent) -> DiagnosticsEvent {
        guard event.eventName == crashEventName,
              var properties = event.eventProperties,
              let report = properties[crashReportProperty] as? String else {
            return event
        }
        properties[crashReportProperty] = CrashCatcher.removingImagePaths(from: report)
        return DiagnosticsEvent(eventName: event.eventName, time: event.time, eventProperties: properties)
    }
}
