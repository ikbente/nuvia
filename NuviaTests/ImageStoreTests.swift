import Foundation
import NuviaCore
import SwiftData
import Testing
import UIKit
@testable import Nuvia

/// Part of the serialized suite, because both use `StubProtocol`.
extension ProductServiceTests {
    private static let front = URL(string: "https://images.openfoodfacts.org/images/products/800/050/008/2379/front_en.10.200.jpg")!

    private static func jpeg(_ side: CGFloat) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side / 2), format: format)
            .jpegData(withCompressionQuality: 0.9) {
                UIColor.systemTeal.setFill()
                $0.fill(CGRect(x: 0, y: 0, width: side, height: side))
            }
    }

    private func store(_ folder: URL, maxBytes: Int = 1_000_000) -> ImageStore {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        return ImageStore(folder: folder, maxBytes: maxBytes, configuration: configuration)
    }

    @Test func picturesAreDownloadedOnceShrunkAndKeptOffline() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let data = Self.jpeg(400)
        StubProtocol.count = 0
        StubProtocol.respond = { _ in (200, data) }
        let store = store(folder)
        // A list asks for the same picture from several rows at once.
        async let first = store.image(.product(Self.front), pixels: 100)
        async let second = store.image(.product(Self.front), pixels: 100)
        let images = await [first, second]
        #expect(images.allSatisfy { $0.map { max($0.size.width, $0.size.height) } == 100 })
        #expect(StubProtocol.count == 1)

        StubProtocol.respond = { _ in throw URLError(.notConnectedToInternet) }
        #expect(await self.store(folder).image(.product(Self.front), pixels: 100) != nil, "kept for the next launch")
        await store.clear()
        #expect(await store.image(.product(Self.front), pixels: 100) == nil)
    }

    @Test func missingPicturesAreNotRequestedAgain() async {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        StubProtocol.count = 0
        StubProtocol.respond = { _ in (404, Data()) }
        let store = store(folder)
        #expect(await store.image(.product(Self.front), pixels: 100) == nil)
        #expect(await store.image(.product(Self.front), pixels: 100) == nil)
        #expect(StubProtocol.count == 1)
        // Anything that is not a picture, and any other server, is refused.
        StubProtocol.respond = { _ in (200, Data("<html>".utf8)) }
        #expect(await self.store(folder).image(.product(Self.front), pixels: 100) == nil)
        StubProtocol.count = 0
        #expect(await store.image(.product(URL(string: "https://example.com/a.jpg")!), pixels: 100) == nil)
        #expect(StubProtocol.count == 0)
    }

    @Test func theCacheStaysWithinItsLimit() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let data = Self.jpeg(400)
        StubProtocol.respond = { _ in (200, data) }
        let store = store(folder, maxBytes: data.count * 3)
        for index in 0..<6 {
            let url = URL(string: "https://images.openfoodfacts.org/images/products/\(index)/front_en.1.200.jpg")!
            #expect(await store.image(.product(url), pixels: 100) != nil)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path()).count <= 3)
    }

    @Test func ownPhotosAreReducedBeforeStorage() async throws {
        let stored = try #require(ImageStore.prepareForStorage(Self.jpeg(3_000)))
        #expect(UIImage(data: stored)?.size == CGSize(width: 1_024, height: 512))
        #expect(ImageStore.prepareForStorage(Data("text".utf8)) == nil)
    }
}

@MainActor
@Suite struct FoodPhotoTests {
    @Test func everyBundledPhotoHasAFoodAndACredit() async throws {
        let credits = FoodPhotoLibrary.credits
        #expect(credits.count > 350)
        for credit in credits.values {
            #expect(FoodLibrary.food(id: FoodLibrary.idPrefix + credit.id) != nil, "\(credit.id)")
            #expect(FoodPhotoLibrary.file(credit.id) != nil, "\(credit.id)")
            #expect(!credit.author.isEmpty && credit.source.hasPrefix("https://commons.wikimedia.org/"), "\(credit.id)")
        }
        let files = Bundle.main.urls(forResourcesWithExtension: "webp", subdirectory: "FoodPhotos") ?? []
        #expect(files.count == credits.count)
        #expect(await ImageStore().image(.bundled("menemen"), pixels: 120) != nil)
    }

    @Test func ownPhotoIsReplacedAndRemoved() throws {
        let context = ModelContext(try Store.inMemory())
        try context.setPhoto(Data([1]), for: "custom:a")
        try context.save()
        try context.setPhoto(Data([2]), for: "custom:a")
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<FoodPhoto>()) == 1)
        #expect(try context.photo(for: "custom:a")?.data == Data([2]))
        try context.setPhoto(nil, for: "custom:a")
        try context.save()
        #expect(try context.photo(for: "custom:a") == nil)
    }
}
