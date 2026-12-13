import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A packaged product. Values are optional because the community database has gaps.
public struct Product: Codable, Hashable, Identifiable, Sendable {
    public var barcode: String
    public var name: String
    public var brand: String
    public var basis: NutritionBasis
    public var calories: Double?
    public var protein: Double?
    public var carbs: Double?
    public var fat: Double?
    public var serving: PortionUnit?
    public var imageURL: URL?
    /// False for a product the user scanned but the database does not know.
    public var isFromOpenFoodFacts: Bool

    public var id: String { barcode }

    /// A product that was not found, to be filled in by hand.
    public init(unknownBarcode barcode: String) {
        self.barcode = barcode
        name = ""
        brand = ""
        basis = .per100g
        isFromOpenFoodFacts = false
    }

    /// Missing values become zero; check `isComplete` before trusting them.
    public var facts: NutritionFacts {
        NutritionFacts(calories: calories ?? 0, protein: protein ?? 0, carbs: carbs ?? 0, fat: fat ?? 0)
    }

    public var isComplete: Bool { calories != nil && protein != nil && carbs != nil && fat != nil }
}

/// Requests and responses of the Open Food Facts API. Only a barcode or a search term is sent.
public enum OpenFoodFacts {
    /// Identifies the app as the API asks, without personal details.
    public static let userAgent = "Nuvia/1.0"

    /// Published limits are 15 product reads and 10 searches a minute; staying below them.
    public static let productLimit = 12
    public static let searchLimit = 8

    private static let fields = [
        "code", "product_name", "product_name_en", "brands", "serving_size", "serving_quantity",
        "serving_quantity_unit", "nutrition_data_per", "nutriments", "image_front_small_url",
    ].joined(separator: ",")

    public static func productRequest(barcode: String) -> URLRequest {
        request("https://world.openfoodfacts.org/api/v2/product/\(barcode).json", query: [])
    }

    public static func searchRequest(_ text: String) -> URLRequest {
        request(
            "https://search.openfoodfacts.org/search",
            query: [URLQueryItem(name: "q", value: plainQuery(text)), URLQueryItem(name: "page_size", value: "25")])
    }

    private static func request(_ address: String, query: [URLQueryItem]) -> URLRequest {
        var components = URLComponents(string: address)!
        components.queryItems = query + [URLQueryItem(name: "fields", value: fields)]
        var request = URLRequest(url: components.url!)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 12
        return request
    }

    /// The search server understands a query language; plain words must not trigger it.
    static func plainQuery(_ text: String) -> String {
        String(text.map { $0.isLetter || $0.isNumber ? $0 : " " })
            .split(separator: " ").prefix(8).joined(separator: " ")
    }

    /// Nil when the product is unknown.
    public static func product(from data: Data) throws -> Product? {
        try JSONDecoder().decode(ProductResponse.self, from: data).product?.product
    }

    /// Products with a name and energy value; others are not useful in a list.
    public static func searchResults(from data: Data) throws -> [Product] {
        var seen = Set<String>()
        return try JSONDecoder().decode(SearchResponse.self, from: data).hits
            .compactMap(\.value?.product)
            .filter { !$0.name.isEmpty && $0.calories != nil && seen.insert($0.barcode).inserted }
    }

    /// EAN-13, UPC-A or EAN-8 with a correct check digit.
    public static func isValidBarcode(_ text: String) -> Bool {
        let digits = text.utf8.map { Int($0) - 48 }
        guard [8, 12, 13].contains(digits.count), digits.allSatisfy((0...9).contains) else { return false }
        let sum = digits.dropLast().reversed().enumerated().reduce(0) { $0 + $1.element * ($1.offset % 2 == 0 ? 3 : 1) }
        return (10 - sum % 10) % 10 == digits.last
    }

    // MARK: Response format

    private struct ProductResponse: Decodable {
        let product: RawProduct?
    }

    private struct SearchResponse: Decodable {
        let hits: [Lossy<RawProduct>]
    }

    /// Turns an unreadable element into nil instead of failing the whole list.
    private struct Lossy<Value: Decodable>: Decodable {
        let value: Value?
        init(from decoder: any Decoder) { value = try? Value(from: decoder) }
    }

    /// The API returns numbers as numbers or strings depending on the record.
    private struct Number: Decodable {
        let value: Double?
        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            let number = (try? container.decode(Double.self))
                ?? (try? container.decode(String.self)).flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) }
            value = number.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        }
    }

    /// One string from the product server, a list such as `["xx:milbona"]` from search.
    private struct Brands: Decodable {
        let text: String
        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let list = try? container.decode([String].self) {
                text = (list.first ?? "").replacingOccurrences(of: "xx:", with: "").capitalized
            } else {
                let joined = (try? container.decode(String.self)) ?? ""
                text = joined.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
            }
        }
    }

    private struct RawProduct: Decodable {
        let code: String
        let product_name: String?
        let product_name_en: String?
        let brands: Brands?
        let serving_quantity: Number?
        let serving_quantity_unit: String?
        let nutrition_data_per: String?
        let nutriments: [String: Number]?
        let image_front_small_url: String?

        var product: Product {
            var product = Product(unknownBarcode: code)
            product.isFromOpenFoodFacts = true
            product.name = [product_name, product_name_en].compactMap { $0 }
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty } ?? ""
            product.brand = brands?.text ?? ""
            let isLiquid = nutrition_data_per == "100ml"
                || (nutrition_data_per != "100g" && serving_quantity_unit?.lowercased() == "ml")
            product.basis = isLiquid ? .per100ml : .per100g

            func value(_ key: String, max limit: Double) -> Double? {
                // Values above the physical maximum are entry errors: treat them as missing.
                nutriments?[key + "_100g"]?.value.flatMap { $0 <= limit ? ($0 * 100).rounded() / 100 : nil }
            }
            product.calories = value("energy-kcal", max: 950)
                ?? value("energy-kj", max: 3975).map { ($0 / 4.184).rounded() }
            product.protein = value("proteins", max: 100)
            product.carbs = value("carbohydrates", max: 100)
            product.fat = value("fat", max: 100)
            if let amount = serving_quantity?.value, amount > 0, amount <= 2_000 {
                product.serving = PortionUnit(label: "serving", amount: amount)
            }
            product.imageURL = image_front_small_url.flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
            return product
        }
    }
}

/// Allows a number of requests per sliding minute.
public struct RateLimiter: Sendable {
    private let limit: Int
    private let window: TimeInterval
    private var recent: [Date] = []

    public init(limit: Int, window: TimeInterval = 60) {
        self.limit = limit
        self.window = window
    }

    /// Records a request and returns true, or returns false when it has to wait.
    public mutating func allow(at now: Date = Date()) -> Bool {
        recent.removeAll { now.timeIntervalSince($0) >= window }
        guard recent.count < limit else { return false }
        recent.append(now)
        return true
    }
}
