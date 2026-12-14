import AVFoundation
import PhotosUI
import SwiftUI

@main
struct FoodVisionApp: App {
    var body: some Scene {
        WindowGroup { FoodVisionView() }
    }
}

/// One photo in, food names out. Everything lives in memory and is replaced by the next photo.
struct FoodVisionView: View {
    private enum Phase {
        case idle
        case analyzing
        case done(Recognition)
        case failed(RecognitionFailure)
    }

    @State private var photo: UIImage?
    @State private var language = PromptLanguage.french
    @State private var phase = Phase.idle
    @State private var item: PhotosPickerItem?
    @State private var showsCamera = false

    private var isAnalyzing: Bool {
        if case .analyzing = phase { true } else { false }
    }

    var body: some View {
        NavigationStack {
            Form {
                modelSection
                photoSection
                analysisSection
                resultSection
            }
            .navigationTitle("Nuvia AI Test")
            .navigationBarTitleDisplayMode(.inline)
        }
        .fullScreenCover(isPresented: $showsCamera) {
            CameraPicker { image in
                showsCamera = false
                if let image { use(image) }
            }
            .ignoresSafeArea()
        }
        .onChange(of: item) { _, item in
            guard let item else { return }
            Task { await load(item) }
        }
        .onChange(of: language) { phase = .idle }
    }

    private var modelSection: some View {
        Section {
            if let unavailable = FoodRecognizer.unavailable {
                FailureRow(failure: unavailable)
            } else {
                LabeledContent("On-device model", value: FoodRecognizer.modelName)
            }
        } footer: {
            Text("Experiment only. Photos stay in memory and are never saved or sent.")
        }
    }

    private var photoSection: some View {
        Section {
            if let photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 280)
                    .accessibilityLabel("Selected photo")
            }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Take Photo", systemImage: "camera") { Task { await openCamera() } }
            }
            PhotosPicker(selection: $item, matching: .images) {
                Label("Choose Photo", systemImage: "photo")
            }
        }
        .disabled(isAnalyzing)
    }

    private var analysisSection: some View {
        Section {
            Picker("Prompt language", selection: $language) {
                ForEach(PromptLanguage.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Button("Analyze Photo", systemImage: "sparkle.magnifyingglass") { Task { await analyze() } }
                .disabled(photo == nil || FoodRecognizer.unavailable != nil)
        }
        .disabled(isAnalyzing)
    }

    @ViewBuilder private var resultSection: some View {
        switch phase {
        case .idle:
            EmptyView()
        case .analyzing:
            Section {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Analyzing on this iPhone…")
                }
            }
        case .done(let result):
            Section("Foods (\(result.language.rawValue))") {
                if result.foods.isEmpty { Text("No food identified") }
                // By position: a repeated name is part of what is being tested.
                ForEach(Array(result.foods.enumerated()), id: \.offset) { Text($0.element) }
            }
            Section {
                LabeledContent(
                    "Response time",
                    value: result.duration.formatted(.units(allowed: [.seconds], fractionalPart: .show(length: 1))))
            } footer: {
                Text("AI suggestions can be wrong. The first analysis can take longer while the model loads.")
            }
        case .failed(let failure):
            Section { FailureRow(failure: failure) }
        }
    }

    private func openCamera() async {
        if await AVCaptureDevice.requestAccess(for: .video) {
            showsCamera = true
        } else {
            phase = .failed(RecognitionFailure(
                title: "No camera access", detail: "Allow the camera for Nuvia AI Test in Settings."))
        }
    }

    private func load(_ item: PhotosPickerItem) async {
        defer { self.item = nil }
        if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
            use(image)
        } else {
            photo = nil
            phase = .failed(RecognitionFailure(title: "This photo could not be read", detail: "Choose another photo."))
        }
    }

    /// Draws the photo upright and at most 2048 pixels long, which keeps memory use low.
    private func use(_ image: UIImage) {
        let scale = min(1, 2048 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        photo = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        phase = .idle
    }

    private func analyze() async {
        guard let image = photo?.cgImage else { return }
        phase = .analyzing
        do throws(RecognitionFailure) {
            phase = .done(try await FoodRecognizer.foods(in: image, language: language))
        } catch {
            phase = .failed(error)
        }
    }
}

private struct FailureRow: View {
    let failure: RecognitionFailure

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(failure.title).font(.headline)
                Text(failure.detail).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
            }
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }
}
