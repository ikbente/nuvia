import Accelerate
import CoreGraphics
import CoreML
import Foundation
import NuviaCore

/// Compares a photo with the names in Nuvia's food list. SigLIP 2 turns the photo into a vector
/// here on the iPhone; the vectors of the names were prepared when the app was built.
actor SigLIPRecognizer {
    static let shared = SigLIPRecognizer()

    private struct FoodList: Decodable {
        /// Ids without `FoodLibrary.idPrefix`.
        let foods: [String]
        /// For each vector, the position of its food: a food has one vector per name.
        let owners: [Int]
    }

    private struct Engine {
        let model: MLModel
        let list: FoodList
        let vectors: [Float]
    }

    private struct Damaged: Error {}

    private static let side = 224
    private static var folder: URL { Bundle.main.bundleURL.appending(path: "SigLIP") }
    private static var modelURL: URL { folder.appending(path: "SigLIP2Image.mlmodelc") }

    private var engine: Engine?

    static var unavailable: RecognitionFailure? {
        guard !FileManager.default.fileExists(atPath: modelURL.path) else { return nil }
        return RecognitionFailure(
            title: String.app("SigLIP 2 is missing"), detail: String.app("This build of the app does not contain the model."))
    }

    /// The five closest foods, best first. There are always five, also for a photo without food.
    func suggestions(in image: CGImage) -> Result<[DishSuggestion], RecognitionFailure> {
        do {
            return .success(try closest(to: vector(of: image), count: 5))
        } catch {
            return .failure(
                RecognitionFailure(title: String.app("SigLIP 2 could not read the photo"), detail: error.localizedDescription))
        }
    }

    /// Frees the model's memory. The next photo loads it again.
    func release() { engine = nil }

    func vector(of image: CGImage) throws -> [Float] {
        let model = try ready().model
        guard let input = model.modelDescription.inputDescriptionsByName.first,
              let constraint = input.value.imageConstraint,
              let output = model.modelDescription.outputDescriptionsByName.keys.first
        else { throw Damaged() }
        let picture = try MLFeatureValue(cgImage: Self.squeezed(image), constraint: constraint)
        let result = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: [input.key: picture]))
        guard let values = result.featureValue(for: output)?.multiArrayValue else { throw Damaged() }
        return (0..<values.count).map { values[$0].floatValue }
    }

    func closest(to vector: [Float], count: Int) throws -> [DishSuggestion] {
        let engine = try ready()
        let owners = engine.list.owners
        guard engine.vectors.count == owners.count * vector.count else { throw Damaged() }
        var scores = [Float](repeating: 0, count: owners.count)
        vDSP_mmul(
            engine.vectors, 1, vector, 1, &scores, 1, vDSP_Length(owners.count), 1, vDSP_Length(vector.count))
        // A food counts with the name that fits best.
        var best = [Float](repeating: -.infinity, count: engine.list.foods.count)
        for (score, owner) in zip(scores, owners) { best[owner] = max(best[owner], score) }
        return best.indices.sorted { best[$0] > best[$1] }.prefix(count).compactMap { index in
            FoodLibrary.food(id: FoodLibrary.idPrefix + engine.list.foods[index]).map {
                DishSuggestion(foodID: $0.id, name: $0.item.name, score: best[index])
            }
        }
    }

    /// Loads the model on first use and keeps it until `release`.
    private func ready() throws -> Engine {
        if let engine { return engine }
        let data = try Data(contentsOf: Self.folder.appending(path: "vectors.bin"))
        let engine = Engine(
            model: try MLModel(contentsOf: Self.modelURL),
            list: try JSONDecoder().decode(
                FoodList.self, from: Data(contentsOf: Self.folder.appending(path: "index.json"))),
            vectors: data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) })
        self.engine = engine
        return engine
    }

    /// The whole photo as a small square, the way the model was trained: squeezed, not cropped.
    private static func squeezed(_ image: CGImage) throws -> CGImage {
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw Damaged() }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let small = context.makeImage() else { throw Damaged() }
        return small
    }
}
