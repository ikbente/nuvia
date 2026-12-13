import NuviaCore
import SwiftData
import SwiftUI

/// A small picture beside a food's name. Always the same size, with a symbol until the picture
/// is there or when there is none, so rows never move and logging never waits.
struct FoodThumbnail: View {
    /// `FoodItem.id`; nil for one-off entries.
    let key: String?
    /// For products that are not in the catalog yet.
    var productURL: URL?

    @ScaledMetric(relativeTo: .body) private var scaled = 46.0
    @Environment(FoodCatalog.self) private var catalog

    private var size: CGFloat { min(scaled, 72) }

    var body: some View {
        FoodPictureView(
            picture: productURL.map(FoodPicture.product) ?? key.flatMap(catalog.picture), points: size,
            symbol: catalog.symbol(key))
            .frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: 11, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// The larger picture on a food's own screen, with its origin.
struct FoodHero: View {
    let key: String
    let name: String
    var productURL: URL?

    @Environment(FoodCatalog.self) private var catalog

    var body: some View {
        if let picture = productURL.map(FoodPicture.product) ?? catalog.picture(key) {
            VStack(alignment: .leading, spacing: 6) {
                FoodPictureView(picture: picture, points: 400, symbol: catalog.symbol(key))
                    .frame(maxWidth: .infinity)
                    .frame(height: 210)
                    .clipShape(.rect(cornerRadius: 16, style: .continuous))
                    .accessibilityElement()
                    .accessibilityLabel("Photo of \(name)")
                    .accessibilityAddTraits(.isImage)
                caption(picture)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func caption(_ picture: FoodPicture) -> some View {
        switch picture {
        case .own: EmptyView()
        case .product: Text("Photo: Open Food Facts contributors, CC BY-SA")
        case .bundled(let id):
            if let credit = FoodPhotoLibrary.credits[id] {
                let origin = "\(credit.author), \(credit.license)"
                Text(credit.isExact ? "Typical example · Photo: \(origin)" : "Representative photo of a similar food · Photo: \(origin)")
            }
        }
    }
}

/// Loads one picture for the space it fills.
struct FoodPictureView: View {
    let picture: FoodPicture?
    /// Longer side on screen.
    let points: CGFloat
    var symbol = "fork.knife"

    @AppStorage(SettingsKey.loadsProductPhotos) private var loadsProductPhotos = true
    @Environment(\.displayScale) private var scale
    @Environment(\.modelContext) private var context
    @State private var loaded: (picture: FoodPicture, image: UIImage)?

    private var isProduct: Bool { if case .product = picture { true } else { false } }

    private var wanted: FoodPicture? { isProduct && !loadsProductPhotos ? nil : picture }

    var body: some View {
        ZStack {
            Rectangle().fill(.fill.quaternary)
            if let loaded, loaded.picture == wanted {
                // A package has to stay readable, a dish may fill the frame.
                if isProduct { Color.white }
                Color.clear.overlay {
                    Image(uiImage: loaded.image)
                        .resizable()
                        .aspectRatio(contentMode: isProduct ? .fit : .fill)
                        .padding(isProduct ? 2 : 0)
                }
                .transition(.opacity)
            } else {
                Image(systemName: symbol)
                    .font(points > 100 ? .largeTitle : .body)
                    .foregroundStyle(.tertiary)
            }
        }
        .clipped()
        .task(id: wanted) { await load() }
    }

    private func load() async {
        guard let wanted, loaded?.picture != wanted else { return }
        var data: Data?
        switch wanted {
        case .own(let key, _):
            data = try? context.photo(for: key)?.data
        case .product:
            // Rows that only scroll past are cancelled here, before anything is requested.
            try? await Task.sleep(for: .milliseconds(120))
            if Task.isCancelled { return }
        case .bundled: break
        }
        let image = await ImageStore.shared.image(wanted, pixels: Int(points * scale), data: data)
        guard let image, !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.15)) { loaded = (wanted, image) }
    }
}

extension FoodCatalog {
    /// Own photo first, then the package, then the bundled photograph. A copy or a recipe of the
    /// user's own never borrows a picture, because it may look different.
    func picture(_ key: String) -> FoodPicture? {
        if let version = ownPhotos[key] { return .own(key: key, version: version) }
        if let url = productPictures[key] { return .product(url) }
        if key.hasPrefix(Product.idPrefix) {
            return ProductLibrary.product(id: key, in: L10n.language)?.imageURL.map(FoodPicture.product)
        }
        guard key.hasPrefix(FoodLibrary.idPrefix) else { return nil }
        let id = String(key.dropFirst(FoodLibrary.idPrefix.count))
        return FoodPhotoLibrary.credits[id] == nil ? nil : .bundled(id)
    }

    func symbol(_ key: String?) -> String {
        guard let key else { return "fork.knife" }
        if key.hasPrefix("recipe:") { return "frying.pan" }
        return FoodLibrary.food(id: key)?.category == .drink ? "cup.and.saucer" : "fork.knife"
    }
}

extension ModelContext {
    func photo(for key: String) throws -> FoodPhoto? {
        try fetch(FetchDescriptor<FoodPhoto>(predicate: #Predicate { $0.foodKey == key })).first
    }

    /// Sets or removes the user's own photo. The caller saves.
    func setPhoto(_ data: Data?, for key: String) throws {
        let existing = try photo(for: key)
        if let data {
            if let existing {
                existing.data = data
                existing.changedAt = .now
            } else {
                insert(FoodPhoto(foodKey: key, data: data))
            }
        } else if let existing {
            delete(existing)
        }
    }
}
