import Foundation
import NuviaCore

/// Looks up packaged products online, with an on-device cache. The only code in the app that
/// uses the network.
actor ProductService {
    static let shared = ProductService()

    enum Failure: LocalizedError {
        case offline, busy, unavailable

        var errorDescription: String? {
            switch self {
            case .offline: String(localized: "You are offline. Your own foods and the built-in library still work.")
            case .busy: String(localized: "Too many lookups in a short time. Wait a minute and try again.")
            case .unavailable: String(localized: "Open Food Facts is not responding. Try again later.")
            }
        }
    }

    private struct Cached: Codable {
        let product: Product
        let fetchedAt: Date
    }

    /// In Caches, apart from the diary: iOS or the user may clear it at any time.
    private let cacheURL: URL
    private let session: URLSession
    private var cache: [String: Cached]?
    private var searches: [String: [Product]] = [:]
    private var productLimiter = RateLimiter(limit: OpenFoodFacts.productLimit)
    private var searchLimiter = RateLimiter(limit: OpenFoodFacts.searchLimit)

    private static let maxCached = 500
    private static let freshFor: TimeInterval = 30 * 24 * 3600

    init(
        cacheURL: URL = .cachesDirectory.appending(path: "products.json"),
        configuration: URLSessionConfiguration = .ephemeral
    ) {
        self.cacheURL = cacheURL
        configuration.httpShouldSetCookies = false
        session = URLSession(configuration: configuration)
    }

    /// A product by barcode, or nil when the database does not know it. Falls back to an older
    /// cached copy when there is no connection.
    func product(barcode: String) async throws -> Product? {
        let cached = loadCache()[barcode]
        if let cached, Date.now.timeIntervalSince(cached.fetchedAt) < Self.freshFor { return cached.product }
        do {
            guard productLimiter.allow() else { throw Failure.busy }
            let data = try await fetch(OpenFoodFacts.productRequest(barcode: barcode), allowsNotFound: true)
            guard let product = try? OpenFoodFacts.product(from: data) else { return nil }
            store([product])
            return product
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if let cached { return cached.product }
            throw error
        }
    }

    func search(_ text: String) async throws -> [Product] {
        let key = text.lowercased()
        if let known = searches[key] { return known }
        guard searchLimiter.allow() else { throw Failure.busy }
        let data = try await fetch(OpenFoodFacts.searchRequest(text), allowsNotFound: false)
        guard let results = try? OpenFoodFacts.searchResults(from: data) else { throw Failure.unavailable }
        searches[key] = results
        return results
    }

    func clearCache() {
        cache = [:]
        searches = [:]
        try? FileManager.default.removeItem(at: cacheURL)
        URLCache.shared.removeAllCachedResponses()
    }

    private func fetch(_ request: URLRequest, allowsNotFound: Bool) async throws -> Data {
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 429 { throw Failure.busy }
            guard status == 200 || (allowsNotFound && status == 404) else { throw Failure.unavailable }
            return data
        } catch let error as URLError {
            switch error.code {
            case .cancelled: throw CancellationError()
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
                throw Failure.offline
            default: throw Failure.unavailable
            }
        }
    }

    private func loadCache() -> [String: Cached] {
        if let cache { return cache }
        let loaded = (try? JSONDecoder().decode([String: Cached].self, from: Data(contentsOf: cacheURL))) ?? [:]
        cache = loaded
        return loaded
    }

    private func store(_ products: [Product]) {
        var all = loadCache()
        for product in products { all[product.barcode] = Cached(product: product, fetchedAt: .now) }
        if all.count > Self.maxCached {
            let keep = all.sorted { $0.value.fetchedAt > $1.value.fetchedAt }.prefix(Self.maxCached)
            all = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        cache = all
        // Losing the cache only costs another download, so a failed write is not an error.
        try? JSONEncoder().encode(all).write(to: cacheURL, options: .atomic)
    }
}
