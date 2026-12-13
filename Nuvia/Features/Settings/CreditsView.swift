import NuviaCore
import SwiftUI

/// Sources of the food data, and author and licence of every bundled photograph.
struct CreditsView: View {
    private var photos: [(name: String, credit: FoodPhotoLibrary.Credit)] {
        FoodPhotoLibrary.credits.values
            .compactMap { credit in
                FoodLibrary.food(id: FoodLibrary.idPrefix + credit.id).map { ($0.item.name, credit) }
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        List {
            Section("Food data") {
                source(
                    "USDA FoodData Central", "SR Legacy, April 2018. Public domain.",
                    "https://fdc.nal.usda.gov")
                source(
                    "ANSES-Ciqual", "French food composition table 2020. License CC BY 4.0. Values rounded.",
                    "https://ciqual.anses.fr")
                source(
                    "Open Food Facts",
                    "Packaged products, selection of \(ProductLibrary.exportedOn). Database license ODbL 1.0, pictures CC BY-SA.",
                    "https://world.openfoodfacts.org")
            }
            Section("Activity data") {
                source(
                    "Compendium of Physical Activities",
                    "2024 edition. Energy use of walking, cycling and running.",
                    "https://pacompendium.com")
            }
            Section {
                ForEach(photos, id: \.credit.id) { photo in
                    HStack(spacing: 12) {
                        FoodThumbnail(key: FoodLibrary.idPrefix + photo.credit.id)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(photo.name)
                            Text("\(photo.credit.author), \(photo.credit.license)")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                            HStack(spacing: 16) {
                                link("Source", photo.credit.source)
                                if let license = photo.credit.licenseURL { link("License", license) }
                            }
                            .font(.footnote)
                        }
                    }
                }
            } header: {
                Text("Photographs")
            } footer: {
                Text("From Wikimedia Commons, cropped and reduced in size. The resized versions are available under the same licenses.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .navigationTitle("Sources and Credits")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func source(_ name: String, _ text: LocalizedStringKey, _ address: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let url = URL(string: address) { Link(name, destination: url) }
            Text(text).font(.footnote).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func link(_ title: LocalizedStringKey, _ address: String) -> some View {
        if let url = URL(string: address) {
            Link(title, destination: url).buttonStyle(.borderless)
        }
    }
}
