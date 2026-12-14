import SwiftUI

/// Only for CardTests. The answer is written by hand and shows every state of the card at once.
@main
struct CardHostApp: App {
    var body: some Scene {
        WindowGroup {
            CardHostView()
                .tint(.brand)
                // Switching the whole simulator does not work reliably on the build machine.
                .preferredColorScheme(CommandLine.arguments.contains("dark") ? .dark : nil)
        }
    }
}

private struct CardHostView: View {
    @State private var run = Run(method: .hybrid, language: .french, answer: .hybrid(Self.result))

    var body: some View {
        ScrollView { RunCard(run: $run).padding(16) }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.page)
    }

    private static var result: HybridResult {
        let suggestions: [HybridResult.Suggestion] = [
            .init(name: "Kuşbaşılı pide", score: 0.173), .init(name: "Lahmacun", score: 0.171),
            .init(name: "Kıymalı pide", score: 0.158), .init(name: "Peynirli pide", score: 0.158),
            .init(name: "Adana kebap", score: 0.157),
        ]
        let reading = PhotoReading(
            content: .oneDish, suggestion: 2, otherDish: nil,
            ingredients: [.init(name: "Viande hachée", isCertain: true), .init(name: "Persil", isCertain: false)],
            separateFoods: [.init(name: "Citron", isCertain: true)])
        return HybridResult(
            suggestions: .done(suggestions, .seconds(1.2)), reading: .done(reading, .seconds(4.6)),
            meal: Meal(suggestions: suggestions, reading: reading), duration: .seconds(6))
    }
}
