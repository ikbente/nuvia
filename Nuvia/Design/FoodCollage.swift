import SwiftUI

/// The picture of a recipe or meal: the user's own photo, otherwise up to four of the foods in it.
/// Nothing is made up: every tile shows a food that really is an ingredient.
struct FoodCollage: View {
    /// `FoodItem.id` of the recipe; nil for meals, which have no photo of their own.
    var ownKey: String?
    let foodKeys: [String]
    let symbol: String

    @Environment(FoodCatalog.self) private var catalog

    var body: some View {
        if let ownKey, let own = catalog.picture(ownKey) {
            FoodPictureView(picture: own, points: 400, symbol: symbol)
        } else {
            let tiles = tiles
            if tiles.isEmpty {
                ZStack {
                    Rectangle().fill(Color.brand.opacity(0.12))
                    Image(systemName: symbol)
                        .font(.largeTitle)
                        .foregroundStyle(Color.brand.opacity(0.7))
                }
            } else {
                HStack(spacing: 2) {
                    column(tiles.enumerated().filter { $0.offset % 2 == 0 }.map(\.element))
                    if tiles.count > 1 { column(tiles.enumerated().filter { $0.offset % 2 == 1 }.map(\.element)) }
                }
            }
        }
    }

    private func column(_ pictures: [FoodPicture]) -> some View {
        VStack(spacing: 2) {
            ForEach(pictures, id: \.self) { FoodPictureView(picture: $0, points: 200) }
        }
    }

    private var tiles: [FoodPicture] {
        foodKeys.reduce(into: []) { tiles, key in
            guard tiles.count < 4, let picture = catalog.picture(key), !tiles.contains(picture) else { return }
            tiles.append(picture)
        }
    }
}
