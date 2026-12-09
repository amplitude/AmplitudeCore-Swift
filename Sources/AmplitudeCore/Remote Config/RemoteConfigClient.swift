//
//  RemoteConfigClient.swift
//  Amplitude-Swift
//
//  Created by Chris Leonavicius on 1/14/25.
//

import Foundation

@available(macOS 10.15, iOS 13.0, watchOS 6.0, tvOS 13.0, *)
protocol RemoteConfigStorage: Sendable {
    func fetchConfig() async throws -> RemoteConfigClient.RemoteConfigInfo?
    func setConfig(_ config: RemoteConfigClient.RemoteConfigInfo?) async throws
}

@available(macOS 10.15, iOS 13.0, watchOS 6.0, tvOS 13.0, *)
public actor RemoteConfigClient: NSObject {

    public enum DeliveryMode: Sendable {
        // Recieve all config updates as they occur
        case all

        /// In release builds, delivers persisted config fetched within the last 15 minutes with source `.cache`,
        /// without making a network request. Otherwise, waits up to the given timeout
        /// for a remote response and falls back to cached config if available.
        case waitForRemote(timeout: TimeInterval = 3)
    }

    public enum Source: Sendable {
        case cache
        case remote
    }

    public enum RemoteConfigError: Error {
        case notInCache
        case invalidServerURL
        case invalidApiKey
        case badResponse
        case preInit
        case cancelled
    }

    struct Config {
        static let usServerURL = "https://sr-client-cfg.amplitude.com/config"
        static let euServerURL = "https://sr-client-cfg.eu.amplitude.com/config"
        static let maxRetries = 3
        static let maxRetryDelay: TimeInterval = 8
        static let minTimeBetweenFetches: TimeInterval = 15 * 60
        static let group = "ios"
    }

    private class CallbackInfo {
        let id: UUID
        let key: String?
        let deliveryMode: DeliveryMode
        let callback: RemoteConfigCallback

        var lastCallbackTime: Date?

        init(id: UUID,
             key: String?,
             deliveryMode: DeliveryMode,
             callback: @escaping RemoteConfigCallback) {
            self.id = id
            self.key = key
            self.deliveryMode = deliveryMode
            self.callback = callback
        }
    }

    struct RemoteConfigInfo: Sendable {
        let config: RemoteConfig
        let lastFetch: Date
    }

    private struct FetchResult: Sendable {
        let configInfo: RemoteConfigInfo
        let source: Source
    }

    public typealias RemoteConfig = [String: Sendable]
    public typealias RemoteConfigCallback = @Sendable (RemoteConfig?, Source, Date?) -> Void
    public typealias RemoteConfigSubscription = Sendable

    private let apiKey: String
    private let serverUrl: String
    private let httpClient: any HttpClient
    private let queue = DispatchQueue(label: "com.amplitude.sessionreplay.remoteconfig", target: .global())
    private let jsonDecoder = JSONDecoder()
    private let storage: RemoteConfigStorage
    private let logger: CoreLogger
    private let maxRetryDelay: TimeInterval
    private let dateProvider: DateProvider

    private var fetchLocalTask: Task<RemoteConfigInfo, Error>
    private var fetchRemoteTask: Task<FetchResult, Error>
    private var callbacks: [CallbackInfo] = []

    public init(apiKey: String,
                serverZone: ServerZone,
                instanceName: String? = nil,
                logger: CoreLogger,
                httpClient: (any HttpClient)? = nil) {
        let serverURL: String
        switch serverZone {
        case .US:
            serverURL = Config.usServerURL
        case .EU:
            serverURL = Config.euServerURL
        }
        self.init(apiKey: apiKey,
                  serverUrl: serverURL,
                  logger: logger,
                  storage: RemoteConfigUserDefaultsStorage(instanceName: instanceName, apiKey: apiKey, serverZone: serverZone),
                  httpClient: httpClient ?? URLSessionHttpClient())
    }

    // 1.5.x signature, kept for binary compatibility with prebuilt Session Replay and Guides & Surveys binaries.
    @available(*, deprecated, message: "Use init(apiKey:serverZone:instanceName:logger:httpClient:)")
    @_disfavoredOverload
    public init(apiKey: String,
                serverZone: ServerZone,
                instanceName: String? = nil,
                logger: CoreLogger) {
        self.init(apiKey: apiKey,
                  serverZone: serverZone,
                  instanceName: instanceName,
                  logger: logger,
                  httpClient: nil)
    }

    init(apiKey: String,
         serverUrl: String,
         logger: CoreLogger = OSLogger(),
         storage: RemoteConfigStorage = RemoteConfigUserDefaultsStorage(),
         maxRetryDelay: TimeInterval = Config.maxRetryDelay,
         dateProvider: DateProvider = DateProvider(),
         httpClient: any HttpClient) {
        self.apiKey = apiKey
        self.serverUrl = serverUrl
        self.logger = logger
        self.storage = storage
        self.httpClient = httpClient
        self.maxRetryDelay = maxRetryDelay
        self.dateProvider = dateProvider

        fetchLocalTask = Task {
            guard let config = try await storage.fetchConfig() else {
                throw RemoteConfigError.notInCache
            }
            return config
        }

        fetchRemoteTask = Task {
            throw RemoteConfigError.preInit
        }

        super.init()

        let isReleaseBuild = AppEnvironment.isReleaseBuild
        fetchRemoteTask = Task.detached { [fetchLocalTask, httpClient = self.httpClient, serverUrl, apiKey, maxRetryDelay, dateProvider, weak self] in
            // Fetch on startup in development so developers can see server changes immediately.
            if isReleaseBuild,
               let cached = try? await fetchLocalTask.value,
               Self.isFresh(cached, at: dateProvider.getDate()) {
                return FetchResult(configInfo: cached, source: .cache)
            }
            let config = try await Self.fetch(httpClient: httpClient,
                                              serverUrl: serverUrl,
                                              apiKey: apiKey,
                                              maxRetryDelay: maxRetryDelay,
                                              dateProvider: dateProvider)
            try? await self?.storage.setConfig(config)
            return FetchResult(configInfo: config, source: .remote)
        }
    }

    /**
     Subscribe for updates to remote config. Callback is guaranteed to be called at least once, whether we are able to fetch a config or not.

     - Parameters:
        - key: A String containing a series of period delimited keys to filter the returned config. Ie, {a: {b: {c: ...}}} would return {b: {c: ...} for "a" or {c: ...} for "a.b"
        - deliveryMode: How the initial callback is sent. See ``RemoteConfigClient/DeliveryMode`` for more details.
        - callback: A block that receives config updates from the cache or the server.
     - Returns: A token that can be used to unsubscribe from updates
     */
    @discardableResult
    public nonisolated func subscribe(key: String? = nil,
                                      deliveryMode: DeliveryMode = .all,
                                      callback: @escaping RemoteConfigCallback) -> RemoteConfigSubscription {
        let id = UUID()
        Task { [weak self] in
            await self?._subscribe(id: id, key: key, deliveryMode: deliveryMode, callback: callback)
        }
        return id
    }

    private func _subscribe(id: UUID,
                            key: String?,
                            deliveryMode: DeliveryMode,
                            callback: @escaping RemoteConfigCallback) {
        let callbackInfo = CallbackInfo(id: id, key: key, deliveryMode: deliveryMode, callback: callback)
        callbacks.append(callbackInfo)

        Task.detached { [weak self, fetchLocalTask, fetchRemoteTask] in
            switch callbackInfo.deliveryMode {
            case .all:
                await withThrowingTaskGroup(of: (configInfo: RemoteConfigInfo, source: Source).self) { [fetchLocalTask, fetchRemoteTask] taskGroup in
                    // send remote first, if it's already complete we can skip the cached response
                    taskGroup.addTask {
                        let result = try await fetchRemoteTask.value
                        return (result.configInfo, result.source)
                    }
                    await Task.yield()
                    taskGroup.addTask {
                        return (try await fetchLocalTask.value, .cache)
                    }
                    var didSendCallback = false
                    while let taskGroupResult = await taskGroup.nextResult() {
                        if case .success(let result) = taskGroupResult {
                            // Both tasks may resolve to the same persisted cache.
                            if case .cache = result.source, didSendCallback {
                                continue
                            }
                            didSendCallback = true

                            await self?.sendCallback(callbackInfo, configInfo: result.configInfo, source: result.source)

                            // no need to send local callbacks if we already have remote
                            if case .remote = result.source {
                                break
                            }
                        }
                    }

                    guard !didSendCallback else {
                        return
                    }

                    await self?.sendCallback(callbackInfo, configInfo: nil, source: .remote)
                }
            case .waitForRemote(timeout: let timeout):
                let fetchTask = Task {
                    let config = try await fetchRemoteTask.value
                    try Task.checkCancellation()
                    return config
                }

                let timeoutTask = Task {
                    try await Task.sleep(nanoseconds: UInt64(timeout * TimeInterval(NSEC_PER_SEC)))
                    try Task.checkCancellation()
                    fetchTask.cancel()
                }

                do {
                    let remoteConfig = try await fetchTask.value
                    timeoutTask.cancel()
                    if let self {
                        await sendCallback(callbackInfo, configInfo: remoteConfig.configInfo, source: remoteConfig.source)
                    }
                } catch {
                    guard let self else {
                        return
                    }
                    // timeout or remote fetch error, try storage
                    if let localConfig = try? await fetchLocalTask.value {
                        await sendCallback(callbackInfo, configInfo: localConfig, source: .cache)
                    } else {
                        await sendCallback(callbackInfo, configInfo: nil, source: .remote)
                    }
                }
            }
        }
    }

        /**
     Removes a callback from receiving future updates.

     - Parameters:
     - token: the result of a subscribe call to unregister for future updates.
     */
    public nonisolated func unsubscribe(_ token: RemoteConfigSubscription) {
        guard let uuid = token as? UUID else {
            return
        }
        Task { [weak self] in
            await self?._unsubscribe(id: uuid)
        }
    }

    private func _unsubscribe(id: UUID) {
        callbacks.removeAll { $0.id == id }
    }

    /**
     Requests a remote config refresh. Refreshes honor the 15-minute cooldown after a successful fetch in all builds.

     At startup, release builds reuse persisted config fetched within the last 15 minutes.
     Non-release builds attempt a network fetch even when the persisted config is fresh.
     */
    public nonisolated func updateConfigs() {
        Task.detached { [weak self] in
            guard let fetchRemoteTask = await self?.fetchRemoteTask,
                  let dateProvider = self?.dateProvider else {
                return
            }
            // wait for any existing fetches to complete
            switch await fetchRemoteTask.result {
            case .success(let result):
                guard !Self.isFresh(result.configInfo, at: dateProvider.getDate()) else {
                    self?.logger.debug(message: "[RemoteConfigClient] Skipping updateConfigs: Too recent")
                    return
                }
            case .failure(let error as RemoteConfigError):
                guard error != .invalidApiKey else {
                    self?.logger.debug(message: "[RemoteConfigClient] Skipping updateConfigs: Invalid API key")
                    return
                }
            case .failure:
                break
            }
            if let updatedRemoteConfig = try await self?._updateConfigs().value, let self {
                for callback in await self.callbacks {
                    switch callback.deliveryMode {
                    case .all:
                        break
                    case .waitForRemote:
                        // Wait until the initial callback from subscribe is fired
                        guard callback.lastCallbackTime != nil else {
                            continue
                        }
                    }

                    await self.sendCallback(callback, configInfo: updatedRemoteConfig.configInfo, source: updatedRemoteConfig.source)
                }
            }
        }
    }

    @discardableResult
    private func _updateConfigs() -> Task<FetchResult, Error> {
        fetchRemoteTask = Task.detached { [httpClient = self.httpClient, serverUrl, apiKey, maxRetryDelay, dateProvider, weak self] in
            let config = try await Self.fetch(httpClient: httpClient,
                                              serverUrl: serverUrl,
                                              apiKey: apiKey,
                                              maxRetryDelay: maxRetryDelay,
                                              dateProvider: dateProvider)
            try? await self?.storage.setConfig(config)
            return FetchResult(configInfo: config, source: .remote)
        }
        return fetchRemoteTask
    }

    private func sendCallback(_ callbackInfo: CallbackInfo, configInfo: RemoteConfigInfo?, source: Source) {
        callbackInfo.lastCallbackTime = dateProvider.getDate()

        var filteredConfig: RemoteConfig?
        if let key = callbackInfo.key {
            filteredConfig = key.split(separator: ".").reduce(configInfo?.config) { config, currentKey in
                return config?[String(currentKey)] as? RemoteConfig
            }
        } else {
            filteredConfig = configInfo?.config
        }

        callbackInfo.callback(filteredConfig, source, configInfo?.lastFetch)
    }

    // MARK: - Fetch

    private static func isFresh(_ configInfo: RemoteConfigInfo, at date: Date) -> Bool {
        return abs(configInfo.lastFetch.timeIntervalSince(date)) < Config.minTimeBetweenFetches
    }

    private static func fetch(httpClient: any HttpClient,
                              serverUrl: String,
                              apiKey: String,
                              maxRetryDelay: TimeInterval,
                              dateProvider: DateProvider) async throws -> RemoteConfigInfo {
        return try await fetch(httpClient: httpClient,
                               request: try makeRequest(serverUrl: serverUrl, apiKey: apiKey),
                               maxRetryDelay: maxRetryDelay,
                               dateProvider: dateProvider)
    }

    private static func fetch(httpClient: any HttpClient,
                              request: URLRequest,
                              maxRetryDelay: TimeInterval,
                              dateProvider: DateProvider,
                              retries: Int = Config.maxRetries) async throws -> RemoteConfigInfo {
        let (data, response) = try await httpClient.data(for: request)

        if let httpResponse = response as? HTTPURLResponse,
           httpResponse.statusCode == 200,
           let rawJson = try? JSONSerialization.jsonObject(with: data, options: []),
           let json = Self.normalizeJSON(json: rawJson) as? [String: Sendable],
           let config = json["configs"] as? [String: Sendable] {
            return RemoteConfigInfo(config: config, lastFetch: dateProvider.getDate())
        }

        let shouldRetry: Bool
        if let httpResponse = response as? HTTPURLResponse {
            switch httpResponse.statusCode {
            case 401, 403:
                throw RemoteConfigError.invalidApiKey
            case 429: // Rate-Limited
                shouldRetry = retries > 0
            case 400..<500:
                throw RemoteConfigError.badResponse
            case 500...599:
                shouldRetry = retries > 0
            default:
                shouldRetry = retries > 0
            }
        } else {
            shouldRetry = retries > 0
        }

        if shouldRetry {
            let delay = maxRetryDelay / exp2(TimeInterval(retries)) * .random(in: 0.4..<1)
            let delayNs = delay * TimeInterval(NSEC_PER_SEC)
            try await Task.sleep(nanoseconds: UInt64(delayNs))
            try Task.checkCancellation()
            return try await fetch(httpClient: httpClient,
                                   request: request,
                                   maxRetryDelay: maxRetryDelay,
                                   dateProvider: dateProvider,
                                   retries: retries - 1)
        } else {
            throw RemoteConfigError.badResponse
        }
    }

    private static func makeRequest(serverUrl: String, apiKey: String) throws -> URLRequest {
        guard var urlComponents = URLComponents(string: serverUrl) else {
            throw RemoteConfigError.invalidServerURL
        }
        guard let encodedApiKey = apiKey.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            throw RemoteConfigError.invalidApiKey
        }

        if !urlComponents.path.hasSuffix("/") {
            urlComponents.path += "/"
        }
        urlComponents.path += encodedApiKey
        urlComponents.queryItems = [
            URLQueryItem(name: "config_group", value: Config.group),
        ]

        guard let url = urlComponents.url else {
            throw RemoteConfigError.invalidServerURL
        }

        return HttpUtil.makeJsonRequest(url: url)
    }

    // Filter out any NSNull values or other nonstandard JSON elements
    // These can crash the standard userdefaults storage
    private static func normalizeJSON(json: Any) -> Any? {
        switch json {
        case let jsonDict as NSDictionary:
            let normalizedJsonDict = NSMutableDictionary()
            for (key, value) in jsonDict {
                if let normalizedValue = normalizeJSON(json: value) {
                    normalizedJsonDict[key] = normalizedValue
                }
            }
            return normalizedJsonDict
        case let jsonArray as NSArray:
            return jsonArray.compactMap { normalizeJSON(json: $0) }
        case is NSString:
            return json
        case is NSNumber:
            return json
        default:
            return nil
        }
    }

    deinit {
        fetchLocalTask.cancel()
        fetchRemoteTask.cancel()
    }
}

@available(macOS 10.15, iOS 13.0, watchOS 6.0, tvOS 13.0, *)
@_spi(Internal)
extension RemoteConfigClient.RemoteConfigError: SanitizableError {
    public var sanitizedDescription: String {
        switch self {
        case .notInCache: return "RemoteConfigError: notInCache"
        case .invalidServerURL: return "RemoteConfigError: invalidServerURL"
        case .invalidApiKey: return "RemoteConfigError: invalidApiKey"
        case .badResponse: return "RemoteConfigError: badResponse"
        case .preInit: return "RemoteConfigError: preInit"
        case .cancelled: return "RemoteConfigError: cancelled"
        }
    }
}

@available(macOS 10.15, iOS 13.0, watchOS 6.0, tvOS 13.0, *)
final class RemoteConfigUserDefaultsStorage: RemoteConfigStorage, @unchecked Sendable {

    private struct Keys {
        static let config = "config"
        static let lastFetch = "lastFetch"
    }

    private let userDefaults: UserDefaults?

    init(instanceName: String? = nil, apiKey: String? = nil, serverZone: ServerZone = .US) {
        var suiteName = "com.amplitude.remoteconfig.cache"
        if let instanceName {
            suiteName += "."
            suiteName += instanceName
        }
        // A different project or server zone must never inherit a cached fetch's cooldown.
        // Legacy unscoped caches cannot establish ownership and are not reused here.
        if let apiKey {
            suiteName += ".\(serverZone.rawValue).\(apiKey)"
        }
        userDefaults = UserDefaults(suiteName: suiteName)
    }

    func fetchConfig() async throws -> RemoteConfigClient.RemoteConfigInfo? {
        guard let userDefaults,
              let config = userDefaults.object(forKey: Keys.config) as? RemoteConfigClient.RemoteConfig,
              let lastFetch = userDefaults.object(forKey: Keys.lastFetch) as? Date else {
            return nil
        }
        return RemoteConfigClient.RemoteConfigInfo(config: config, lastFetch: lastFetch)
    }

    func setConfig(_ configInfo: RemoteConfigClient.RemoteConfigInfo?) async throws {
        guard let userDefaults else {
            return
        }
        userDefaults.set(configInfo?.config, forKey: Keys.config)
        userDefaults.set(configInfo?.lastFetch, forKey: Keys.lastFetch)
    }
}
