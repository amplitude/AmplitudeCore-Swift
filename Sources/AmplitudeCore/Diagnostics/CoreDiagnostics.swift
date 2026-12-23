//
//  CoreDiagnosticsClient.swift
//  AmplitudeCore
//
//  Created by Jin Xu on 10/22/25.
//

import Foundation

@available(iOS 13.0, macOS 10.15, watchOS 6.0, tvOS 13.0, *)
@_spi(Internal)
public protocol CoreDiagnostics: Actor {
    func setTag(name: String, value: String) async
    func setTags(_ tags: [String: String]) async
    func getTag(name: String) async -> String?
    func getTags() async -> [String: String]
    func increment(name: String, size: Int) async
    func recordHistogram(name: String, value: Double) async
    func recordEvent(name: String, properties: [String: any Sendable]?) async
    func flush() async

    /// Whether the previous session ended with a crash.
    var didLastRunCrash: Bool { get async }
}

@available(iOS 13.0, macOS 10.15, watchOS 6.0, tvOS 13.0, *)
@_spi(Internal)
public extension CoreDiagnostics {

    func increment(name: String) async {
        await increment(name: name, size: 1)
    }

    nonisolated func setTag(name: String, value: String) {
        Task.detached {
            await self.setTag(name: name, value: value)
        }
    }

    nonisolated func setTags(_ tags: [String: String]) {
        Task.detached {
            await self.setTags(tags)
        }
    }

    nonisolated func getTag(name: String, completion: @escaping @Sendable (String?) -> Void) {
        Task.detached {
            let value = await self.getTag(name: name)
            completion(value)
        }
    }

    nonisolated func getTags(completion: @escaping @Sendable ([String: String]) -> Void) {
        Task.detached {
            let tags = await self.getTags()
            completion(tags)
        }
    }

    nonisolated func increment(name: String, size: Int = 1) {
        Task.detached(priority: .utility) {
            await self.increment(name: name, size: size)
        }
    }

    nonisolated func recordHistogram(name: String, value: Double) {
        Task.detached(priority: .utility) {
            await self.recordHistogram(name: name, value: value)
        }
    }

    nonisolated func recordEvent(name: String, properties: [String: any Sendable]? = nil) {
        Task.detached(priority: .utility) {
            await self.recordEvent(name: name, properties: properties)
        }
    }

    nonisolated func didLastRunCrash(completion: @escaping @Sendable (Bool) -> Void) {
        Task.detached {
            let crashed = await self.didLastRunCrash
            completion(crashed)
        }
    }
}

struct DiagnosticsEvent: Codable, Sendable {
    let eventName: String
    let time: TimeInterval
    let eventProperties: [String: any Sendable]?

    enum CodingKeys: String, LogSafeCodingKey {
        case eventName = "event_name"
        case time
        case eventProperties = "event_properties"
    }

    init(eventName: String, time: TimeInterval, eventProperties: [String: any Sendable]?) {
        self.eventName = eventName
        self.time = time
        self.eventProperties = eventProperties
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        eventName = try container.decode(String.self, forKey: .eventName)
        time = try container.decode(TimeInterval.self, forKey: .time)
        if let jsonValueDict = try container.decodeIfPresent([String: JSONValue].self, forKey: .eventProperties) {
            eventProperties = jsonValueDict.mapValues { $0.toAny() }
        } else {
            eventProperties = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(eventName, forKey: .eventName)
        try container.encode(time, forKey: .time)

        // Convert [String: Any] to [String: JSONValue] for encoding
        let jsonValueDict = eventProperties?.compactMapValues { JSONValue.from($0) }
        try container.encode(jsonValueDict, forKey: .eventProperties)
    }
}

struct HistogramStats: Codable {
    var count: Int
    var min: Double
    var max: Double
    var sum: Double

    private enum CodingKeys: String, LogSafeCodingKey {
        case count, min, max, sum
    }

    init(count: Int = 0,
         min: Double = Double.infinity,
         max: Double = -Double.infinity,
         sum: Double = 0,
    ) {
        self.count = count
        self.min = min
        self.max = max
        self.sum = sum
    }
}

struct HistogramResult: Codable {
    let count: Int
    let min: Double
    let max: Double
    let avg: Double

    private enum CodingKeys: String, LogSafeCodingKey {
        case count, min, max, avg
    }
}

struct DiagnosticsSnapshot: Sendable {
    let tags: [String: String]
    let counters: [String: Int]
    let histograms: [String: HistogramStats]
    let events: [DiagnosticsEvent]
}

struct DiagnosticsPayload: Codable {
    let tags: [String: String]
    let counters: [String: Int]
    let histogram: [String: HistogramResult]
    let events: [DiagnosticsEvent]

    private enum CodingKeys: String, LogSafeCodingKey {
        case tags, counters, histogram, events
    }
}
