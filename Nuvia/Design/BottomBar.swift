import SwiftUI

/// The main navigation: four places and, in the middle, the action used most. Drawn here because
/// the system's tab bar has no larger centre button.
struct BottomBar: View {
    let tab: AppTab
    let select: (AppTab) -> Void
    let add: () -> Void

    /// Room it needs above the safe area.
    static let reservedHeight: CGFloat = 62

    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            item(.diary)
            item(.progress)
            addButton
            item(.recipes)
            item(.profile)
        }
        .padding(.horizontal, 6)
        .frame(height: 62)
        // Behind the buttons: around them, its bright edge would run across the Add button.
        .background { Color.clear.glassEffect(.regular, in: .capsule) }
        .padding(.horizontal, 14)
        // Closer to the edge than the safe area, like the system's own bar.
        .offset(y: 12)
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: tab)
        .sensoryFeedback(.selection, trigger: tab)
        // Five columns cannot grow further; a long press shows the large version.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private func item(_ item: AppTab) -> some View {
        let isSelected = item == tab
        return Button { select(item) } label: {
            VStack(spacing: 3) {
                Image(systemName: item.symbol)
                    .symbolVariant(isSelected ? .fill : .none)
                    .font(.system(size: 20, weight: .medium))
                    .frame(height: 24)
                Text(item.title)
                    .font(.caption2.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.primary))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if isSelected {
                    Capsule()
                        .fill(Color.brand.opacity(0.13))
                        .padding(.vertical, 5)
                        .matchedGeometryEffect(id: "selection", in: namespace)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tab-\(item.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Label(item.title, systemImage: item.symbol)
        }
    }

    private var addButton: some View {
        Button(action: add) {
            Image(systemName: "plus")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Color.onBrand)
                .frame(width: 60, height: 60)
                .background(Color.brand.gradient, in: .circle)
                .shadow(color: Color.brand.opacity(0.35), radius: 10, y: 4)
                .contentShape(.circle)
        }
        .buttonStyle(PressedScale())
        .offset(y: -10)
        .padding(.horizontal, 4)
        .accessibilityLabel("Add")
        .accessibilityIdentifier("add")
        .accessibilityShowsLargeContentViewer { Label("Add", systemImage: "plus") }
    }
}

/// Shrinks slightly while pressed.
struct PressedScale: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

extension View {
    /// Keeps the content of a tab, and of every screen opened from it, above the bottom bar.
    /// Belongs on the first screen inside the tab's `NavigationStack`.
    func reservesBottomBar() -> some View { background(BottomBarSpace().frame(width: 0, height: 0)) }
}

/// A `safeAreaInset` around a `NavigationStack` does not reach the screens inside it, so the room
/// is reserved on the navigation controller, like the system's own tab bar does.
private struct BottomBarSpace: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController {
        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            reserve()
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            reserve()
        }

        private func reserve() {
            guard let navigation = navigationController,
                navigation.additionalSafeAreaInsets.bottom != BottomBar.reservedHeight
            else { return }
            navigation.additionalSafeAreaInsets.bottom = BottomBar.reservedHeight
        }
    }
}

extension AppTab {
    var title: LocalizedStringKey {
        switch self {
        case .diary: "Diary"
        case .progress: "Progress"
        case .recipes: "Recipes"
        case .profile: "Profile"
        }
    }

    var symbol: String {
        switch self {
        case .diary: "book"
        case .progress: "chart.bar"
        case .recipes: "frying.pan"
        case .profile: "person"
        }
    }
}
