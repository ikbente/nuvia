import CoreGraphics
import ImageIO
import XCTest
@testable import FoodVision

/// All three methods on the same photos. It measures and prints, because the quality of a model is
/// a finding and not something a build can pass or fail.
@MainActor
final class ComparisonTests: XCTestCase {
    /// Nuvia's photos of known foods, with the kind of meal they show. Mixed, so that a run which
    /// has to stop early still covers every group.
    private let photos: [(files: [String], kind: PhotoContent)] = [
        (["lahmacun"], .oneDish), (["ratatouille"], .oneDish), (["omelette-herbs"], .oneDish),
        (["chicken-breast-cooked", "rice-cooked", "broccoli"], .separateFoods),
        ([], .noFood),
        (["yaprak-sarma-zeytinyagli"], .oneDish), (["quiche-lorraine"], .oneDish), (["pasta-bolognese"], .oneDish),
        (["salmon-cooked", "potato-boiled", "tomato"], .separateFoods),
        (["iskender"], .oneDish), (["nicoise-salad"], .oneDish), (["roast-chicken"], .oneDish),
        (["banana"], .separateFoods),
        (["menemen"], .oneDish), (["beef-burgundy"], .oneDish), (["mashed-potatoes"], .oneDish),
        (["manti-yogurtlu"], .oneDish), (["croque-monsieur"], .oneDish),
        (["karniyarik"], .oneDish), (["soup-onion"], .oneDish),
        (["doner-et-durum"], .oneDish), (["tartiflette"], .oneDish),
        (["mercimek-corbasi"], .oneDish), (["crepe"], .oneDish),
        (["su-boregi"], .oneDish), (["kuru-fasulye"], .oneDish), (["adana-kebap"], .oneDish),
    ]

    func testCompareAllMethods() async throws {
        let clock = ContinuousClock()
        let start = clock.now
        // A simulator that has just started can need a while to offer the model.
        while HybridRecognizer.unavailable != nil, clock.now - start < .seconds(120) {
            try await Task.sleep(for: .seconds(5))
        }
        if let failure = HybridRecognizer.unavailable {
            print("RESULT 00 not compared: \(failure.title), \(failure.detail)")
            throw XCTSkip(failure.title)
        }

        var done = 0
        var answered = 0
        var kinds = 0
        var dishes = 0
        var first = 0
        var picked = 0
        for (index, photo) in photos.enumerated() where clock.now - start < .seconds(20 * 60) {
            let number = String(format: "%02d", index + 1)
            let title = photo.files.isEmpty ? "no food" : photo.files.joined(separator: " + ")
            let image = try picture(of: photo.files)
            let apple = await outcome { () async throws(RecognitionFailure) in
                try await FoodRecognizer.foods(in: image, language: .french)
            }
            let siglip = try await SigLIPRecognizer.shared.suggestions(in: image)
            let hybrid = await HybridRecognizer.run(on: image, language: .french)
            done += 1

            print("RESULT \(number) \(title) | Apple: \(apple)")
            print("RESULT \(number) \(title) | SigLIP 2: \(siglip.map { "\($0.food.nameFR) \($0.score)" }.joined(separator: ", "))")
            print("RESULT \(number) \(title) | Hybrid: \(line(hybrid))")
            XCTAssertEqual(
                hybrid.suggestions.value?.map(\.name), siglip.map(\.food.nameFR), "Hybrid keeps SigLIP 2's ranking")
            guard let reading = hybrid.reading.value else { continue }
            answered += 1
            if reading.content == photo.kind { kinds += 1 }
            if photo.kind == .oneDish {
                dishes += 1
                if siglip.first?.food.id == photo.files[0] { first += 1 }
                if reading.pick(from: siglip.map(\.food.id)) == photo.files[0] { picked += 1 }
            }
        }
        print("RESULT 99 photos \(done) of \(photos.count), answered by Apple in Hybrid \(answered), kind of photo right \(kinds)")
        print("RESULT 99 of \(dishes) dishes: SigLIP 2 first right \(first), Apple's choice among the five right \(picked)")
        if answered == 0 { throw XCTSkip("The simulator offers Apple's model but it answers nothing") }
    }

    private func outcome(_ work: () async throws(RecognitionFailure) -> Recognition) async -> String {
        do {
            let result = try await work()
            return "\(result.foods.joined(separator: ", ")) (\(result.duration))"
        } catch {
            return "FAILED \(error.title): \(error.detail)".replacing("\n", with: " ")
        }
    }

    private func line(_ result: HybridResult) -> String {
        func names(_ foods: [Meal.Item]) -> String {
            foods.map { $0.isCertain ? $0.name : $0.name + "?" }.joined(separator: ", ")
        }
        let total = result.duration.map { "\($0)" } ?? ""
        switch result.reading {
        case .failed(let failure):
            return "FAILED \(failure.title): \(failure.detail)".replacing("\n", with: " ")
        case .waiting, .running:
            return "unfinished"
        case .done(let reading, _):
            let dish = result.meal?.dish
            return "\(reading.content), choice \(reading.suggestion), own name \(reading.otherDish ?? "-")"
                + " => dish \(dish?.name ?? "-") [\(names(dish?.ingredients ?? []))]\(dish?.doubt == nil ? "" : " UNSURE")"
                + ", foods [\(names(result.meal?.foods ?? []))] (\(total))"
        }
    }

    /// One photo as it is, or several side by side. Without any, a drawn landscape.
    private func picture(of files: [String]) throws -> CGImage {
        let images = try files.map { file in
            let url = Bundle(for: Self.self).bundleURL.appending(path: "FoodPhotos/\(file).webp")
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil), file)
            return try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil), file)
        }
        if images.count == 1 { return images[0] }
        let width = images.isEmpty ? 800 : images.map(\.width).reduce(0, +)
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: 600, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        var x = 0
        for image in images {
            context.draw(image, in: CGRect(x: x, y: 0, width: image.width, height: 600))
            x += image.width
        }
        if images.isEmpty {
            context.setFillColor(CGColor(red: 0.5, green: 0.75, blue: 0.95, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
            context.setFillColor(CGColor(red: 0.25, green: 0.5, blue: 0.3, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 800, height: 220))
            context.setFillColor(CGColor(red: 0.45, green: 0.45, blue: 0.5, alpha: 1))
            context.addLines(between: [CGPoint(x: 100, y: 220), CGPoint(x: 350, y: 500), CGPoint(x: 600, y: 220)])
            context.fillPath()
        }
        return try XCTUnwrap(context.makeImage())
    }
}
