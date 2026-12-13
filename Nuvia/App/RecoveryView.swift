import SwiftUI

/// Shown when the database cannot be opened. Offers retry and rescue, never deletion.
struct RecoveryView: View {
    let error: any Error
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Your diary could not be opened", systemImage: "externaldrive.badge.exclamationmark")
        } description: {
            Text("Nothing has been deleted. Try again, or restart your iPhone. Save a copy of the database files before reinstalling Nuvia, because removing the app removes its data.")
            Text(error.localizedDescription)
                .font(.footnote)
        } actions: {
            Button(action: retry) { Text("Try Again").foregroundStyle(Color.onBrand) }
                .buttonStyle(.borderedProminent)
            if !Store.files.isEmpty {
                ShareLink("Save Database Files", items: Store.files)
            }
        }
    }
}
