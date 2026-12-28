import Foundation

public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.httpAdditionalHeaders = ["User-Agent": "RDE-rename"]
        session = URLSession(configuration: configuration)
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, response)
    }
}

/// Lässt höchstens `count` Abfragen je `interval` durch.
actor RateLimiter {
    private let count: Int
    private let interval: Duration
    private var starts: [ContinuousClock.Instant] = []

    init(count: Int, per interval: Duration) {
        self.count = count
        self.interval = interval
    }

    func acquire() async throws {
        while true {
            let now = ContinuousClock.now
            starts.removeAll { now - $0 >= interval }
            guard starts.count >= count, let oldest = starts.first else {
                starts.append(now)
                return
            }
            try await Task.sleep(until: oldest + interval, clock: .continuous)
        }
    }
}

/// Holt JSON von einem Anbieter: mit Cache, Limit und Wiederholung. Gleiche Abfragen laufen nur einmal.
actor APIClient {
    private static let maximumRetries = 3

    private let provider: ProviderID
    private let transport: any HTTPTransport
    private let cache: ResponseCache?
    private let limiter: RateLimiter
    private let backoff: Duration
    /// Erkennt Fehler, die ein Anbieter nur im Text der Antwort meldet.
    private let failure: @Sendable (Data) -> ProviderError?
    private let quota: DailyQuota?
    private var running: [String: Task<Data, any Error>] = [:]

    init(provider: ProviderID, transport: any HTTPTransport, cache: ResponseCache?, limiter: RateLimiter,
         backoff: Duration = .seconds(1), quota: DailyQuota? = nil,
         failure: @escaping @Sendable (Data) -> ProviderError? = { _ in nil }) {
        self.provider = provider
        self.transport = transport
        self.cache = cache
        self.limiter = limiter
        self.backoff = backoff
        self.quota = quota
        self.failure = failure
    }

    /// - Parameter cacheKey: Adresse **ohne** Schlüssel. `nil` umgeht den Cache.
    func get(_ request: URLRequest, cacheKey: String?) async throws -> Data {
        guard let cacheKey else { return try await fetch(request) }
        if let task = running[cacheKey] { return try await task.value }
        let task = Task {
            if let data = await cache?.data(for: cacheKey) { return data }
            let data = try await fetch(request)
            // Eine unlesbare Antwort soll nicht 30 Tage lang stören.
            if (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) != nil {
                await cache?.store(data, for: cacheKey)
            }
            return data
        }
        running[cacheKey] = task
        defer { running[cacheKey] = nil }
        return try await task.value
    }

    private func fetch(_ request: URLRequest) async throws -> Data {
        var attempt = 0
        while true {
            try await quota?.use()
            try await limiter.acquire()
            let data: Data
            let response: HTTPURLResponse
            do {
                (data, response) = try await transport.send(request)
            } catch let error as URLError {
                switch error.code {
                case .cancelled: throw CancellationError()
                case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: throw ProviderError.offline
                default: throw ProviderError.unavailable(provider)
                }
            }
            if response.statusCode < 500, let error = failure(data) { throw error }
            switch response.statusCode {
            case 200..<300: return data
            case 401, 403: throw ProviderError.invalidKey(provider)
            case 404: throw ProviderError.notFound
            case 429, 500...599:
                guard attempt < Self.maximumRetries else {
                    throw response.statusCode == 429
                        ? ProviderError.limitReached(provider) : ProviderError.unavailable(provider)
                }
                let wanted = response.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init)
                try await Task.sleep(for: max(backoff * (1 << attempt), .seconds(min(wanted ?? 0, 30))))
                attempt += 1
            default: throw ProviderError.unavailable(provider)
            }
        }
    }
}
