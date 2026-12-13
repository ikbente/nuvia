import SwiftUI

struct DiaryView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("Nothing logged yet", systemImage: "book", description: Text("Meals you log will appear here, day by day."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.page)
                .navigationTitle("Diary")
        }
    }
}
