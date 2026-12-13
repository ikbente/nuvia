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
            guard let data = try await fetch(OpenFoodFacts.productRequest(barcode: barcode)) else { return nil }
            let found: Product?
            do { found = try OpenFoodFacts.product(from: data) } catch { throw Failure.unavailable }
            if let found { store(found) }
            return found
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
        guard let data = try await fetch(OpenFoodFacts.searchRequest(text)),
            let results = try? OpenFoodFacts.searchResults(from: data)
        else { throw Failure.unavailable }
        searches[key] = results
        return results
    }

    func clearCache() {
        cache = [:]
        searches = [:]
        try? FileManager.default.removeItem(at: cacheURL)
        URLCache.shared.removeAllCachedResponses()
    }

    /// The response body, or nil when the server answers "not found".
    private func fetch(_ request: URLRequest) async throws -> Data? {
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            switch status {
            case 200: return data
            case 404: return nil
            case 429: throw Failure.busy
            default: throw Failure.unavailable
            }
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

    private func store(_ product: Product) {
        var all = loadCache()
        all[product.barcode] = Cached(product: product, fetchedAt: .now)
        if all.count > Self.maxCached {
            let keep = all.sorted { $0.value.fetchedAt > $1.value.fetchedAt }.prefix(Self.maxCached)
            all = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        cache = all
        // Losing the cache only costs another download, so a failed write is not an error.
        try? JSONEncoder().encode(all).write(to: cacheURL, options: .atomic)
    }
}
