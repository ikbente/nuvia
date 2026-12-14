import NuviaCore
import SwiftUI

/// Everything the Add button opens.
enum AddAction: String, CaseIterable {
    case search, photo, scan, quickCalories, meal, recipe

    @MainActor @ViewBuilder
    func view(day: DayKey) -> some View {
        switch self {
        case .search: AddFoodView(request: AddFoodRequest(day: day))
        case .photo: FoodScannerView(request: AddFoodRequest(day: day))
        case .scan: AddFoodView(request: AddFoodRequest(day: day), startsScanning: true)
        case .quickCalories: QuickCaloriesView(request: AddFoodRequest(day: day))
        case .meal: MealEditorView(draft: MealDraft(), saved: nil)
        case .recipe: RecipeEditorView(draft: RecipeDraft(), recipe: nil)
        }
    }
}

/// The choices behind the Add button.
struct AddMenu: View {
    let day: DayKey
    let today: DayKey
    let choose: (AddAction) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var contentHeight: CGFloat = 400

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add")
                        .font(.title2.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    if day != today {
                        Text("For \(Text(day.noon(), format: .dateTime.weekday(.wide).day().month(.wide)))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                search
                photo
                // Not a lazy grid, so both tiles of a row stay equally tall when one title wraps.
                Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                    if typeSize.isAccessibilitySize {
                        scan
                        quickCalories
                        meal
                        recipe
                    } else {
                        GridRow {
                            scan
                            quickCalories
                        }
                        GridRow {
                            meal
                            recipe
                        }
                    }
                }
            }
            .padding(.horizontal, Metrics.pagePadding)
            .padding(.top, 26)
            .padding(.bottom, 8)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.page)
        .presentationDetents([.height(contentHeight), .large])
        .presentationDragIndicator(.visible)
    }

    private var search: some View {
        Button { choose(.search) } label: {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .font(.title3.weight(.semibold))
                Text("Search foods")
                    .font(.headline)
                Spacer()
            }
            .foregroundStyle(Color.onBrand)
            .padding(.horizontal, 18)
            .frame(minHeight: 58)
            .background(Color.brand.gradient, in: .rect(cornerRadius: Metrics.cornerRadius, style: .continuous))
        }
        .buttonStyle(PressedScale())
        .accessibilityIdentifier("add-search")
    }

    private var photo: some View {
        Button { choose(.photo) } label: {
            HStack(spacing: 12) {
                Image(systemName: "camera.viewfinder")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.tint)
                    .frame(width: 40, height: 40)
                    .background(Color.brand.opacity(0.12), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI Food Scanner")
                        .font(.body.weight(.semibold))
                    Text("Estimates a meal from a photo")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .surface(padding: 14)
        }
        .buttonStyle(PressedScale())
        .accessibilityIdentifier("add-photo")
    }

    private var scan: some View { tile(.scan, "Scan Barcode", "barcode.viewfinder") }
    private var quickCalories: some View { tile(.quickCalories, "Quick Calories", "bolt") }
    private var meal: some View { tile(.meal, "New Meal", "takeoutbag.and.cup.and.straw") }
    private var recipe: some View { tile(.recipe, "New Recipe", "frying.pan") }

    private func tile(_ action: AddAction, _ title: LocalizedStringKey, _ symbol: String) -> some View {
        Button { choose(action) } label: {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: symbol)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.tint)
                    .frame(width: 40, height: 40)
                    .background(Color.brand.opacity(0.12), in: .circle)
                Text(title)
                    .font(.body.weight(.semibold))
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .surface(padding: 14)
        }
        .buttonStyle(PressedScale())
        .accessibilityIdentifier("add-\(action.rawValue)")
    }
}
