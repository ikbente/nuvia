import SwiftUI

struct TrendsView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("No history yet", systemImage: "chart.bar.xaxis", description: Text("Trends appear once you have logged a few days."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.page)
                .navigationTitle("Progress")
        }
    }
}
