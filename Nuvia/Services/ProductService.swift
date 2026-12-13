import Foundation
import NuviaCore

/// Looks up packaged products online, with an on-device cache.
actor ProductService {
    static let shared = ProductService()

    enum Failure: LocalizedError {
        case offline, busy, unavailable

        var errorDescription: String? {
            switch self {
            case .offline: String.app("You are offline. Your own foods and the built-in library still work.")
            case .busy: String.app("Too many lookups in a short time. Wait a minute and try again.")
            case .unavailable: String.app("Open Food Facts is not responding. Try again later.")
            }
        }
    }

    private struct Cached<Value: Codable>: Codable {
        let value: Value
        let fetchedAt: Date

        func isFresh(for interval: TimeInterval) -> Bool { Date.now.timeIntervalSince(fetchedAt) < interval }
    }

    /// Everything found before, to answer repeated and offline lookups.
    private struct Cache: Codable {
        var products: [String: Cached<Product>] = [:]
        var searches: [String: Cached<[Product]>] = [:]
    }

    /// In Caches, apart from the diary: iOS or the user may clear it at any time.
    private let cacheURL: URL
    private let session: URLSession
    private var cache: Cache?
    private var productLimiter = RateLimiter(limit: OpenFoodFacts.productLimit)
    private var searchLimiter = RateLimiter(limit: OpenFoodFacts.searchLimit)

    private static let maxProducts = 500
    private static let maxSearches = 60
    private static let day: TimeInterval = 24 * 3600

    init(
        cacheURL: URL = .cachesDirectory.appending(path: "open-food-facts.json"),
        configuration: URLSessionConfiguration = .ephemeral
    ) {
        self.cacheURL = cacheURL
        configuration.httpShouldSetCookies = false
        session = URLSession(configuration: configuration)
    }

    /// A product by barcode, or nil when the database does not know it. Without a connection,
    /// falls back to an older copy or the bundled selection.
    func product(barcode: String, language: LibraryLanguage = .english) async throws -> Product? {
        let cached = loadCache().products[barcode]
        if let cached, cached.isFresh(for: 30 * Self.day) { return cached.value }
        do {
            guard productLimiter.allow() else { throw Failure.busy }
            guard let data = try await fetch(OpenFoodFacts.productRequest(barcode: barcode)) else { return nil }
            let found: Product?
            do { found = try OpenFoodFacts.product(from: data, language: language) } catch { throw Failure.unavailable }
            if let found { store { $0.products[barcode] = Cached(value: found, fetchedAt: .now) } }
            return found
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if let known = cached?.value ?? ProductLibrary.product(barcode: barcode, in: language) { return known }
            throw error
        }
    }

    /// Products matching `text`, best first. Repeated searches are answered from the cache.
    func search(_ text: String, language: LibraryLanguage = .english) async throws -> [Product] {
        let key = "\(language.rawValue) \(text.lowercased())"
        let cached = loadCache().searches[key]
        if let cached, cached.isFresh(for: 7 * Self.day) { return cached.value }
        do {
            guard searchLimiter.allow() else { throw Failure.busy }
            guard let data = try await fetch(OpenFoodFacts.searchRequest(text)),
                let results = try? OpenFoodFacts.searchResults(from: data, query: text, language: language)
            else { throw Failure.unavailable }
            store { $0.searches[key] = Cached(value: results, fetchedAt: .now) }
            return results
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if let cached { return cached.value }
            throw error
        }
    }

    func clearCache() {
        cache = Cache()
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

    private func loadCache() -> Cache {
        if let cache { return cache }
        let loaded = (try? JSONDecoder().decode(Cache.self, from: Data(contentsOf: cacheURL))) ?? Cache()
        cache = loaded
        return loaded
    }

    private func store(_ change: (inout Cache) -> Void) {
        var all = loadCache()
        change(&all)
        all.products = Self.newest(all.products, limit: Self.maxProducts)
        all.searches = Self.newest(all.searches, limit: Self.maxSearches)
        cache = all
        // Losing the cache only costs another download, so a failed write is not an error.
        try? JSONEncoder().encode(all).write(to: cacheURL, options: .atomic)
    }

    private static func newest<Value: Codable>(_ all: [String: Cached<Value>], limit: Int) -> [String: Cached<Value>] {
        guard all.count > limit else { return all }
        let kept = all.sorted { $0.value.fetchedAt > $1.value.fetchedAt }.prefix(limit)
        return Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })
    }
}
