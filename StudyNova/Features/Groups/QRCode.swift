//
//  QRCode.swift
//  StudyNova
//
//  QR codes for joining groups and live quizzes.
//    - QRCodeView: draws a QR code with Core Image (no third-party library)
//    - QRScannerSheet: live camera scanner using VisionKit's
//      DataScannerViewController. Asks for camera permission (the reason
//      text is NSCameraUsageDescription in Info.plist) and falls back to
//      a helpful message on devices / simulators without a camera.
//  Sprint 11 (QR codes)
//

import SwiftUI
import CoreImage.CIFilterBuiltins
import VisionKit
import AVFoundation
import Vision

struct QRCodeView: View {
    let text: String

    var body: some View {
        if let image = Self.makeImage(text) {
            Image(uiImage: image)
                .interpolation(.none)   // keep the squares sharp when scaled
                .resizable()
                .scaledToFit()
                .padding(Spacing.m)
                .background(.white, in: .rect(cornerRadius: 16))
        } else {
            Image(systemName: "qrcode").resizable().scaledToFit()
        }
    }

    static func makeImage(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage,
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    /// Pulls the 6-digit code out of "studynova://join?code=123456",
    /// "studynova://live?code=123456" or a bare "123456".
    static func code(from scanned: String) -> String? {
        if Validators.isSixDigitCode(scanned) { return scanned }
        guard let items = URLComponents(string: scanned)?.queryItems,
              let code = items.first(where: { $0.name == "code" })?.value,
              Validators.isSixDigitCode(code) else { return nil }
        return code
    }
}

struct QRScannerSheet: View {
    var title = "Scan Group QR Code"
    var onCode: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var permission = AVCaptureDevice.authorizationStatus(for: .video)

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                content
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task {
                if permission == .notDetermined {
                    _ = await AVCaptureDevice.requestAccess(for: .video)
                    permission = AVCaptureDevice.authorizationStatus(for: .video)
                }
            }
        }
    }

    @ViewBuilder private var content: some View {
        if !DataScannerViewController.isSupported {
            ContentUnavailableView("Camera not available",
                                   systemImage: "camera.badge.ellipsis",
                                   description: Text("Scanning needs a device with a camera. Type the 6-digit code instead."))
                .foregroundStyle(.white)
        } else if permission == .denied || permission == .restricted {
            ContentUnavailableView {
                Label("Camera access is off", systemImage: "camera.fill")
            } description: {
                Text("Allow camera access in Settings to scan QR codes, or type the code instead.")
            } actions: {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(.borderedProminent)
            }
            .foregroundStyle(.white)
        } else if permission == .authorized {
            DataScannerRepresentable { scanned in
                if let code = QRCodeView.code(from: scanned) {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    onCode(code)
                }
            }
            .ignoresSafeArea()
            .overlay {
                RoundedRectangle(cornerRadius: 24).strokeBorder(.white, lineWidth: 4)
                    .frame(width: 250, height: 250)
                    .accessibilityHidden(true)
            }
            .overlay(alignment: .bottom) {
                Text("Point your camera at the QR code")
                    .font(.headline).foregroundStyle(.white)
                    .padding().background(.black.opacity(0.5), in: .capsule)
                    .padding(.bottom, Spacing.xl)
            }
        } else {
            ProgressView().tint(.white)
        }
    }
}

/// Wraps VisionKit's scanner, recognising QR codes only.
struct DataScannerRepresentable: UIViewControllerRepresentable {
    var onScan: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onScan: (String) -> Void
        private var handled = false
        init(onScan: @escaping (String) -> Void) { self.onScan = onScan }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !handled else { return }
            for item in items {
                if case .barcode(let barcode) = item, let value = barcode.payloadStringValue {
                    handled = QRCodeView.code(from: value) != nil
                    onScan(value)
                    if handled { return }
                }
            }
        }
    }
}
