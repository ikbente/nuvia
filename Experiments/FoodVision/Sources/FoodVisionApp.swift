import AVFoundation
import PhotosUI
import SwiftUI

@main
struct FoodVisionApp: App {
    var body: some Scene {
        WindowGroup { FoodVisionView().tint(.brand) }
    }
}

/// One photo, analyzed by the method the user selects. The answers stay side by side until the
/// next photo. Everything lives in memory and nothing is saved.
struct FoodVisionView: View {
    @State private var photo: UIImage?
    @State private var photoFailure: RecognitionFailure?
    /// Changes only when the user selects another method, never because one fails.
    @State private var method = RecognitionMethod.apple
    @State private var language = PromptLanguage.french
    @State private var runs: [Run] = []
    @State private var latest: Run.ID?
    @State private var isAnalyzing = false
    @State private var item: PhotosPickerItem?
    @State private var showsCamera = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 14) {
                        photoCard
                        ModelPicker(method: $method, language: $language)
                            .disabled(isAnalyzing)
                        // Hybrid shows the progress of its stages itself.
                        if isAnalyzing, method != .hybrid { progressCard }
                        results
                        Text("Experiment only. AI suggestions can be wrong. Photos stay in memory and are never saved or sent.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                            .id("end")
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: isAnalyzing) {
                    withAnimation(reduceMotion ? nil : .smooth) {
                        if isAnalyzing {
                            proxy.scrollTo("end", anchor: .bottom)
                        } else if let latest {
                            // The start of the answer, because Hybrid's is longer than the screen.
                            proxy.scrollTo(latest, anchor: .top)
                        }
                    }
                }
            }
            .background(Color.page)
            .safeAreaInset(edge: .bottom) { analyzeButton }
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
        #if DEBUG
        // The UI tests pass the path of a food photo, which the simulator's library does not have.
        .task {
            if let path = UserDefaults.standard.string(forKey: "photo"), let image = UIImage(contentsOfFile: path) {
                use(image)
            }
        }
        #endif
        .onChange(of: item) { _, item in
            guard let item else { return }
            Task { await load(item) }
        }
    }

    private var photoCard: some View {
        VStack(spacing: 14) {
            if let photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
                    .frame(maxWidth: .infinity, maxHeight: 280)
                    .accessibilityLabel("Selected photo")
                    .accessibilityIdentifier("selectedPhoto")
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "fork.knife")
                        .font(.title)
                        .foregroundStyle(Color.brand)
                        .accessibilityHidden(true)
                    Text("Take or choose a photo of a meal")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.vertical, 12)
            }
            if let photoFailure { FailureNotice(failure: photoFailure) }
            HStack(spacing: 10) {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { Task { await openCamera() } } label: { sourceLabel("Camera", "camera") }
                }
                PhotosPicker(selection: $item, matching: .images) { sourceLabel("Library", "photo") }
                    .accessibilityIdentifier("library")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(isAnalyzing)
        }
        .surface()
    }

    /// Not tied to the main actor, because `PhotosPicker` builds its label outside it.
    nonisolated private func sourceLabel(_ title: LocalizedStringKey, _ symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
    }

    private var progressCard: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text("\(method.title) is analyzing on this iPhone…")
        }
        .surface()
        .accessibilityElement(children: .combine)
    }

    private var results: some View {
        ForEach($runs) { RunCard(run: $0) }
    }

    private var analyzeButton: some View {
        Button { Task { await analyze() } } label: {
            Label("Analyze with \(method.shortTitle)", systemImage: "sparkle.magnifyingglass")
                .font(.headline)
                .foregroundStyle(canAnalyze ? AnyShapeStyle(Color.onBrand) : AnyShapeStyle(.secondary))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .disabled(!canAnalyze)
        .accessibilityIdentifier("analyze")
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        // Opaque: text scrolling behind a disabled glass button would show through it.
        .background(Color.page)
    }

    private var canAnalyze: Bool { photo != nil && !isAnalyzing && method.unavailable == nil }

    private func openCamera() async {
        if await AVCaptureDevice.requestAccess(for: .video) {
            showsCamera = true
        } else {
            photoFailure = RecognitionFailure(
                title: "No camera access", detail: "Allow the camera for Nuvia AI Test in Settings.")
        }
    }

    private func load(_ item: PhotosPickerItem) async {
        defer { self.item = nil }
        if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
            use(image)
        } else {
            photoFailure = RecognitionFailure(title: "This photo could not be read", detail: "Choose another photo.")
        }
    }

    /// Draws the photo upright and at most 2048 pixels long, which keeps memory use low. Every
    /// method receives this same picture.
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
        photoFailure = nil
        runs = []
    }

    private func analyze() async {
        guard let image = photo?.cgImage else { return }
        isAnalyzing = true
        defer { isAnalyzing = false }
        await method.run(on: image, language: language) { run in
            latest = run.id
            if let index = runs.firstIndex(where: { $0.id == run.id }) {
                runs[index] = run
            } else {
                runs.append(run)
            }
        }
    }
}
