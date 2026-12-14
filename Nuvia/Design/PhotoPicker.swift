import AVFoundation
import PhotosUI
import SwiftUI

/// Adds, replaces or removes the user's own photo of a food. The photo is resized at once and
/// saved with the food, never on its own.
struct OwnPhotoSection: View {
    @Binding var photo: Data?

    @State private var item: PhotosPickerItem?
    @State private var showsLibrary = false
    @State private var showsCamera = false
    @State private var failed = false

    var body: some View {
        Section {
            if let photo, let image = UIImage(data: photo) {
                Color.clear
                    .frame(height: 170)
                    .overlay { Image(uiImage: image).resizable().scaledToFill() }
                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
                    .listRowInsets(EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
                    .accessibilityElement()
                    .accessibilityLabel("Your photo")
            }
            Menu {
                Button("Choose Photo", systemImage: "photo") { showsLibrary = true }
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button("Take Photo", systemImage: "camera") { showsCamera = true }
                }
                if photo != nil {
                    Button("Remove Photo", systemImage: "trash", role: .destructive) { photo = nil }
                }
            } label: {
                Label(photo == nil ? "Add Photo" : "Change Photo", systemImage: "camera")
            }
        } footer: {
            if failed { Text("This photo could not be read.") }
        }
        .photosPicker(isPresented: $showsLibrary, selection: $item, matching: .images)
        .fullScreenCover(isPresented: $showsCamera) {
            CameraPicker { store($0) }.ignoresSafeArea()
        }
        .onChange(of: item) { _, item in
            guard let item else { return }
            Task {
                store(try? await item.loadTransferable(type: Data.self))
                self.item = nil
            }
        }
    }

    private func store(_ data: Data?) {
        guard let data else { return }
        Task {
            let prepared = await Task.detached { ImageStore.prepareForStorage(data) }.value
            failed = prepared == nil
            if let prepared { withAnimation { photo = prepared } }
        }
    }
}

/// The system camera. The photo is handed over in memory and not added to the photo library.
struct CameraPicker: UIViewControllerRepresentable {
    let onPhoto: (Data?) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator { data in
            onPhoto(data)
            dismiss()
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let finish: (Data?) -> Void

        init(finish: @escaping (Data?) -> Void) { self.finish = finish }

        func imagePickerController(
            _ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            finish((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.9))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { finish(nil) }
    }
}
