import SwiftUI

struct FoodsView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("No foods yet", systemImage: "fork.knife", description: Text("Your foods and the Turkish food library will live here."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.page)
                .navigationTitle("Foods")
        }
    }
}
