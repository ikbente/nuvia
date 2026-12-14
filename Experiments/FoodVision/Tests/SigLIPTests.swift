import ImageIO
import XCTest
@testable import FoodVision

/// Runs the real model on Nuvia's own food photos and compares it with Google's original.
final class SigLIPTests: XCTestCase {
    private struct Photos: Decodable {
        let ids: [String]
        let topFive: Double
    }

    func testMatchesTheOriginalModel() async throws {
        XCTAssertNil(SigLIPRecognizer.unavailable)
        let resources = Bundle(for: Self.self).bundleURL
        let photos = try JSONDecoder().decode(
            Photos.self, from: Data(contentsOf: resources.appending(path: "Reference/photos.json")))
        let reference = try Data(contentsOf: resources.appending(path: "Reference/pictures.bin"))
            .withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        let length = reference.count / photos.ids.count
        XCTAssertGreaterThan(photos.ids.count, 100)

        var similarities: [Float] = []
        var first = 0
        var firstFive = 0
        for (index, id) in photos.ids.enumerated() {
            let url = resources.appending(path: "FoodPhotos/\(id).webp")
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil), id)
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil), id)
            let vector = try await SigLIPRecognizer.shared.vector(of: image)
            XCTAssertEqual(vector.count, length)
            similarities.append(zip(vector, reference[(index * length)...]).reduce(0) { $0 + $1.0 * $1.1 })
            let closest = try await SigLIPRecognizer.shared.closest(to: vector, count: 5).map(\.food.id)
            if closest.first == id { first += 1 }
            if closest.contains(id) { firstFive += 1 }
        }

        let count = Double(photos.ids.count)
        let average = Double(similarities.reduce(0, +)) / count
        print("RESULT photos \(photos.ids.count), first \(Double(first) / count), first five \(Double(firstFive) / count)")
        print("RESULT original first five \(photos.topFive), similarity average \(average), lowest \(similarities.min()!)")
        XCTAssertGreaterThan(average, 0.97, "The photos reach the model differently than intended")
        XCTAssertGreaterThan(Double(firstFive) / count, photos.topFive - 0.03)
    }
}
