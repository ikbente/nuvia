import Foundation
import ImageIO
import NuviaCore
import UIKit

/// Where the picture of a food comes from.
enum FoodPicture: Hashable, Sendable {
    /// The user's own photo. `version` changes when the photo does.
    case own(key: String, version: Int)
    /// Front of a package, at Open Food Facts.
    case product(URL)
    /// Photograph bundled with the app, by food id without prefix.
    case bundled(String)
}

/// Loads, shrinks and remembers pictures. Product pictures are downloaded once and kept in
/// Caches; everything else is on the device already.
actor ImageStore {
    static let shared = ImageStore()

    private struct Key: Hashable {
        let picture: FoodPicture
        let pixels: Int
    }

    private let folder: URL
    private let session: URLSession
    private let maxBytes: Int
    private let memory = NSCache<NSString, UIImage>()
    private var running: [Key: Task<UIImage?, Never>] = [:]
    /// Pictures that could not be loaded, so that scrolling does not ask again and again.
    private var failures: [URL: Date] = [:]
    private static let retryAfter: TimeInterval = 120

    init(
        folder: URL = .cachesDirectory.appending(path: "ProductPictures"), maxBytes: Int = 100_000_000,
        configuration: URLSessionConfiguration = .ephemeral
    ) {
        self.folder = folder
        self.maxBytes = maxBytes
        configuration.httpShouldSetCookies = false
        configuration.httpMaximumConnectionsPerHost = 4
        configuration.timeoutIntervalForRequest = 15
        session = URLSession(configuration: configuration)
        memory.totalCostLimit = 40_000_000
    }

    /// The picture with its longer side at most `pixels` long, or nil when there is none to show.
    /// `data` supplies the user's own photos, which live in the database.
    func image(_ picture: FoodPicture, pixels: Int, data: Data? = nil) async -> UIImage? {
        let key = Key(picture: picture, pixels: pixels)
        let name = "\(picture)-\(pixels)" as NSString
        if let known = memory.object(forKey: name) { return known }
        if let task = running[key] { return await task.value }
        let task = Task { await load(picture, pixels: pixels, data: data) }
        running[key] = task
        let image = await task.value
        running[key] = nil
        if let image { memory.setObject(image, forKey: name, cost: Int(image.size.width * image.size.height) * 4) }
        return image
    }

    private func load(_ picture: FoodPicture, pixels: Int, data: Data?) async -> UIImage? {
        switch picture {
        case .own:
            return data.flatMap { Self.shrink($0, to: pixels) }
        case .bundled(let id):
            guard let url = FoodPhotoLibrary.file(id), let data = try? Data(contentsOf: url) else { return nil }
            return Self.shrink(data, to: pixels)
        case .product(let url):
            let address = Product.image(url, pixels > 260 ? .large : .small)
            return await download(address).flatMap { Self.shrink($0, to: pixels) }
        }
    }

    // MARK: Product pictures

    private func download(_ url: URL) async -> Data? {
        let file = folder.appending(path: Self.fileName(url))
        if let data = try? Data(contentsOf: file) {
            // Marks it as recently used, so it is kept when space is needed.
            try? FileManager.default.setAttributes([.modificationDate: Date.now], ofItemAtPath: file.path())
            return data
        }
        guard url.scheme == "https", url.host() == "images.openfoodfacts.org" else { return nil }
        if let failed = failures[url], Date.now.timeIntervalSince(failed) < Self.retryAfter { return nil }
        var request = URLRequest(url: url)
        request.setValue(OpenFoodFacts.userAgent, forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: request),
            (response as? HTTPURLResponse)?.statusCode == 200, data.count < 5_000_000,
            CGImageSourceCreateWithData(data as CFData, nil).map(CGImageSourceGetCount) ?? 0 > 0
        else {
            failures[url] = .now
            return nil
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
        trim()
        return data
    }

    /// Deletes the pictures that were not seen for the longest time.
    private func trim() {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        let known = files.compactMap { file -> (url: URL, size: Int, used: Date)? in
            guard let values = try? file.resourceValues(forKeys: keys) else { return nil }
            return (file, values.fileSize ?? 0, values.contentModificationDate ?? .distantPast)
        }
        var total = known.reduce(0) { $0 + $1.size }
        guard total > maxBytes else { return }
        for file in known.sorted(by: { $0.used < $1.used }) where total > maxBytes * 8 / 10 {
            try? FileManager.default.removeItem(at: file.url)
            total -= file.size
        }
    }

    func clear() {
        memory.removeAllObjects()
        failures = [:]
        try? FileManager.default.removeItem(at: folder)
    }

    private static func fileName(_ url: URL) -> String {
        url.path().replacingOccurrences(of: "/images/products/", with: "").replacingOccurrences(of: "/", with: "-")
    }

    // MARK: Shrinking

    /// Decodes straight to the size needed instead of loading the full picture first.
    static func shrink(_ data: Data, to pixels: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(
                source, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: pixels,
                    kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true,
                ] as CFDictionary)
        else { return nil }
        return UIImage(cgImage: image)
    }

    /// A photo as it is stored: at most 1,024 pixels, without location or camera details.
    static func prepareForStorage(_ data: Data) -> Data? {
        shrink(data, to: 1_024)?.jpegData(compressionQuality: 0.8)
    }
}

/// Photographs bundled with the app. Built by `tools/build_photos.py`.
enum FoodPhotoLibrary {
    struct Credit: Codable, Identifiable, Sendable {
        /// Food id without prefix.
        let id: String
        let author: String
        let license: String
        let licenseURL: String?
        let source: String
        /// False when the photo shows a close relative of the food, not the food itself.
        let isExact: Bool
    }

    static let credits: [String: Credit] = {
        guard let url = Bundle.main.url(forResource: "credits", withExtension: "json", subdirectory: folder),
            let all = try? JSONDecoder().decode([Credit].self, from: Data(contentsOf: url))
        else { return [:] }
        return Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }()

    private static let folder = "FoodPhotos"

    static func file(_ id: String) -> URL? {
        Bundle.main.url(forResource: id, withExtension: "webp", subdirectory: folder)
    }
}
