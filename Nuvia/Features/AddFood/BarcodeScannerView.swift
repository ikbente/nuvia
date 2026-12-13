import AVFoundation
import NuviaCore
import SwiftData
import SwiftUI
import Vision
import VisionKit

/// Scans or accepts a barcode and finds its product: first among the user's own foods, which
/// works offline and keeps corrections, then in Open Food Facts.
struct BarcodeScannerView: View {
    enum Result {
        case own(FoodItem)
        case product(Product)
    }

    private enum Phase: Equatable {
        case scanning
        case loading(String)
        case notFound(String)
        case failed(String, barcode: String)
    }

    let onResult: (Result) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.modelContext) private var context
    @State private var phase = Phase.scanning
    @State private var cameraAccess = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var typed = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                camera
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.fill.tertiary)
                    .clipShape(.rect(cornerRadius: Metrics.cornerRadius, style: .continuous))
                    .overlay { status }
                HStack {
                    TextField("Type the barcode number", text: $typed)
                        .keyboardType(.numberPad)
                        .monospacedDigit()
                    Button("Look Up") { lookUp(typed) }
                        .fontWeight(.semibold)
                        .disabled(!OpenFoodFacts.isValidBarcode(typed))
                }
                .surface()
            }
            .padding(Metrics.pagePadding)
            .background(Color.page)
            .navigationTitle("Scan Barcode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }.tint(.primary)
                }
            }
        }
        .task {
            if cameraAccess == .notDetermined && DataScannerViewController.isSupported {
                _ = await AVCaptureDevice.requestAccess(for: .video)
                cameraAccess = AVCaptureDevice.authorizationStatus(for: .video)
            }
        }
        .task(id: phase) { await load() }
        .sensoryFeedback(.success, trigger: phase) { _, new in if case .loading = new { true } else { false } }
    }

    @ViewBuilder
    private var camera: some View {
        if !DataScannerViewController.isSupported {
            ContentUnavailableView(
                "No scanner on this device", systemImage: "barcode.viewfinder",
                description: Text("Type the number below the barcode instead."))
        } else if cameraAccess == .authorized {
            if phase == .scanning {
                CameraScanner { lookUp($0) }
            }
        } else if cameraAccess != .notDetermined {
            ContentUnavailableView {
                Label("Camera access is off", systemImage: "camera")
            } description: {
                Text("Allow the camera in Settings, or type the number below the barcode.")
            } actions: {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        switch phase {
        case .scanning: EmptyView()
        case .loading(let barcode):
            ProgressView { Text(barcode).monospacedDigit() }
                .controlSize(.large)
        case .notFound(let barcode):
            ContentUnavailableView {
                Label("Product not found", systemImage: "barcode")
            } description: {
                Text("Open Food Facts has no entry for \(barcode). Enter it once and Nuvia will recognise it next time.")
            } actions: {
                Button("Enter Manually") { onResult(.product(Product(unknownBarcode: barcode))) }
                    .fontWeight(.semibold)
                Button("Scan Again") { phase = .scanning }
            }
        case .failed(let message, let barcode):
            ContentUnavailableView {
                Label("Lookup failed", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { phase = .loading(barcode) }
                    .fontWeight(.semibold)
                Button("Enter Manually") { onResult(.product(Product(unknownBarcode: barcode))) }
            }
        }
    }

    private func lookUp(_ barcode: String) {
        guard OpenFoodFacts.isValidBarcode(barcode) else { return }
        if case .loading = phase { return }
        phase = .loading(barcode)
    }

    private func load() async {
        guard case .loading(let barcode) = phase else { return }
        do {
            if let food = try context.food(barcode: barcode) {
                onResult(.own(food.item))
            } else if let product = try await ProductService.shared.product(barcode: barcode, language: L10n.language) {
                onResult(.product(product))
            } else {
                phase = .notFound(barcode)
            }
        } catch is CancellationError {
        } catch {
            phase = .failed(error.localizedDescription, barcode: barcode)
        }
    }
}

extension ModelContext {
    func food(barcode: String) throws -> Food? {
        try fetch(FetchDescriptor<Food>(predicate: #Predicate { $0.barcode == barcode })).first
    }
}

/// Live camera view that reports the first barcode it reads.
private struct CameraScanner: UIViewControllerRepresentable {
    let onScan: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        // UPC-A codes are read as EAN-13 with a leading zero.
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8])],
            recognizesMultipleItems: false, isHighFrameRateTrackingEnabled: false, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        if !scanner.isScanning { try? scanner.startScanning() }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan) }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private let onScan: (String) -> Void

        init(onScan: @escaping (String) -> Void) { self.onScan = onScan }

        func dataScanner(
            _ scanner: DataScannerViewController, didAdd added: [RecognizedItem], allItems: [RecognizedItem]
        ) {
            for case .barcode(let code) in added {
                if let text = code.payloadStringValue, OpenFoodFacts.isValidBarcode(text) {
                    onScan(text)
                    return
                }
            }
        }
    }
}
