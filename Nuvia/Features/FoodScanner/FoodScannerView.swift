import AVFoundation
import NuviaCore
import PhotosUI
import SwiftUI

/// Turns a photo into a meal to review. The photo is read on the iPhone, stays in memory and is
/// gone when the screen closes. Nothing reaches the diary before the review is confirmed.
struct FoodScannerView: View {
    private enum Phase {
        case choosing
        case working(FoodScanner.Stage)
        case failed(RecognitionFailure)
        case nothingFound
        case review(ScanDraft)
    }

    /// One run of one method on the current photo.
    private struct Attempt: Equatable {
        let id = UUID()
        let method: RecognitionMethod
    }

    let request: AddFoodRequest

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(FoodCatalog.self) private var catalog
    @AppStorage(SettingsKey.recognitionMethod) private var usual = RecognitionMethod.standard
    @State private var phase = Phase.choosing
    @State private var photo: UIImage?
    @State private var attempt: Attempt?
    @State private var item: PhotosPickerItem?
    @State private var showsLibrary = false
    @State private var showsCamera = false
    @State private var cameraIsOff = false
    @State private var photoFailed = false
    @State private var searches = false

    var body: some View {
        NavigationStack {
            content
                .background(Color.page)
                .navigationTitle("AI Food Scanner")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", systemImage: "xmark") { dismiss() }.tint(.primary)
                    }
                }
        }
        .interactiveDismissDisabled(photo != nil)
        .photosPicker(isPresented: $showsLibrary, selection: $item, matching: .images)
        .fullScreenCover(isPresented: $showsCamera) { CameraPicker(onPhoto: use).ignoresSafeArea() }
        .sheet(isPresented: $searches, onDismiss: { dismiss() }) { AddFoodView(request: request) }
        .alert("Camera access is off", isPresented: $cameraIsOff) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow the camera in Settings, or choose a photo you already have.")
        }
        .onChange(of: item) { _, item in
            guard let item else { return }
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                self.item = nil
                if data == nil { photoFailed = true }
                use(data)
            }
        }
        .task(id: attempt) { await scan() }
        #if DEBUG
        .onAppear {
            guard photo == nil else { return }
            if let demo = DebugLaunch.scanDraft {
                photo = DebugLaunch.scanPhoto
                phase = .review(demo)
            } else if let picture = DebugLaunch.scanPhoto {
                photo = picture
                attempt = Attempt(method: usual)
            }
        }
        #endif
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .choosing:
            start
        case .working(let stage):
            result { progress(stage) }
        case .failed(let failure):
            result { problem(failure) }
        case .nothingFound:
            result { nothing }
        case .review(let draft):
            ScanReviewView(draft: draft, photo: photo, request: request, onFinish: { dismiss() })
        }
    }

    // MARK: Photo

    private var start: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    Image(systemName: "camera.viewfinder")
                        .font(.system(size: 44, weight: .light))
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    Text("A photo becomes a meal you can check")
                        .font(.title2.weight(.semibold))
                    Text("Nuvia suggests foods and amounts and looks up their values. You correct what is wrong. Nothing is saved before you confirm.")
                        .foregroundStyle(.secondary)
                    Label("The photo is read on this iPhone and not kept.", systemImage: "lock")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .surface()
                if photoFailed {
                    Label("This photo could not be read.", systemImage: "exclamationmark.triangle")
                        .font(.subheadline)
                }
                VStack(alignment: .leading, spacing: 10) {
                    LabeledContent("Method") {
                        Picker("Method", selection: $usual) {
                            ForEach(RecognitionMethod.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                    }
                    Text(usual.summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if let failure = usual.unavailable {
                        Label {
                            Text(verbatim: "\(failure.title). \(failure.detail)")
                        } icon: {
                            Image(systemName: "exclamationmark.triangle")
                        }
                        .font(.footnote)
                        .foregroundStyle(Color.attention)
                    }
                }
                .surface()
            }
            .padding(Metrics.pagePadding)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button("Choose Photo", systemImage: "photo") { showsLibrary = true }
                        .font(.headline)
                        .frame(minHeight: 44)
                    PrimaryButton(title: "Take Photo", action: takePhoto)
                } else {
                    PrimaryButton(title: "Choose Photo") { showsLibrary = true }
                }
            }
            .disabled(usual.unavailable != nil)
        }
    }

    private func takePhoto() {
        if [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .video)) {
            cameraIsOff = true
        } else {
            showsCamera = true
        }
    }

    private func use(_ data: Data?) {
        guard let data else { return }
        Task {
            let image = await Task.detached { ImageStore.shrink(data, to: 2_048) }.value
            photoFailed = image == nil
            guard let image else { return }
            photo = image
            attempt = Attempt(method: usual)
        }
    }

    // MARK: Recognition

    private func scan() async {
        guard let attempt, let photo, let image = photo.cgImage else { return }
        let method = attempt.method
        do throws(RecognitionFailure) {
            let scan = try await FoodScanner.scan(image, with: method) { phase = .working($0) }
            guard !Task.isCancelled else { return }
            guard !scan.isEmpty else {
                phase = .nothingFound
                return
            }
            var draft = ScanDraft(
                scan: scan, language: L10n.language, own: catalog.userItems.filter { $0.source != .logged })
            let questions = draft.portionQuestions
            let hints = await FoodScanner.portions(of: questions.map(\.name), in: image, with: method) {
                phase = .working($0)
            }
            guard !Task.isCancelled else { return }
            var known: [ScanDraft.Item.ID: PortionHint] = [:]
            for (question, hint) in zip(questions, hints) { known[question.id] = hint }
            draft.apply(known) { catalog.item($0) }
            phase = .review(draft)
        } catch {
            if !Task.isCancelled { phase = .failed(error) }
        }
    }

    private func result(@ViewBuilder content: () -> some View) -> some View {
        ScrollView {
            VStack(spacing: 22) {
                if let photo { ScanPhoto(image: photo, height: 240) }
                content()
            }
            .frame(maxWidth: .infinity)
            .padding(Metrics.pagePadding)
        }
    }

    private func progress(_ stage: FoodScanner.Stage) -> some View {
        VStack(spacing: 14) {
            ProgressView().controlSize(.large)
            switch stage {
            case .dish: Text("Comparing with Nuvia’s foods…")
            case .foods: Text("Looking at the meal…")
            case .amounts: Text("Estimating the amounts…")
            }
        }
        .foregroundStyle(.secondary)
        .padding(.top, 12)
    }

    private func problem(_ failure: RecognitionFailure) -> some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Text(failure.title)
                    .font(.title3.weight(.semibold))
                if let method = attempt?.method {
                    Text("Method: \(method.title)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text(failure.detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("scanFailure")
            choices(RecognitionMethod.allCases.filter { $0 != attempt?.method && $0.unavailable == nil })
        }
    }

    private var nothing: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Text("No food found")
                    .font(.title3.weight(.semibold))
                Text("Try a brighter photo that shows the whole plate, or search for the foods.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            choices([])
        }
    }

    /// Another method is only ever used after a tap, and only for this photo.
    private func choices(_ methods: [RecognitionMethod]) -> some View {
        VStack(spacing: 10) {
            ForEach(methods) { method in
                Button("Use \(method.title) for This Photo") { attempt = Attempt(method: method) }
                    .accessibilityIdentifier("use-\(method.rawValue)")
            }
            Button("Try Again") { attempt = Attempt(method: attempt?.method ?? usual) }
            Button("Choose Another Photo") {
                photo = nil
                attempt = nil
                phase = .choosing
            }
            Button("Search Foods Instead") { searches = true }
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }
}

struct ScanPhoto: View {
    let image: UIImage
    let height: CGFloat

    var body: some View {
        Color.clear
            .frame(height: height)
            .overlay { Image(uiImage: image).resizable().scaledToFill() }
            .clipShape(.rect(cornerRadius: 16, style: .continuous))
            .accessibilityElement()
            .accessibilityLabel("Your photo")
    }
}

extension Color {
    /// Something the user should look at. Always next to a symbol and a text.
    static let attention = Color(light: 0x9A5200, dark: 0xF0A83C)
}

/// The method the scanner starts with.
struct ScannerSettingsView: View {
    @AppStorage(SettingsKey.recognitionMethod) private var method = RecognitionMethod.standard

    var body: some View {
        Form {
            Section {
                Picker("Method", selection: $method) {
                    ForEach(RecognitionMethod.allCases) { method in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(method.title)
                            Text(method.summary)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            if let failure = method.unavailable {
                                Text(failure.title)
                                    .font(.footnote)
                                    .foregroundStyle(Color.attention)
                            }
                        }
                        .tag(method)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("Method")
            } footer: {
                Text("When a method cannot run, Nuvia tells you and never switches to another one by itself.")
            }
            Section {
                Text("Photos are read on this iPhone and discarded when the scanner closes. Calories come from Nuvia’s foods, never from the model.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .navigationTitle("AI Food Scanner")
        .navigationBarTitleDisplayMode(.inline)
    }
}
