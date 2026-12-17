//
//  MaterialPreviewView.swift
//  StudyNova
//
//  Opens an uploaded file (PDF, slides, Word, image) in Quick Look.
//  From Sprint 8 the toolbar also links to Generate for that file.
//  Sprint 7 (uploading materials)
//

import SwiftUI
import QuickLook

/// Opens an uploaded file in Quick Look after downloading it from Storage.
struct MaterialPreviewView: View {
    let material: StudyMaterial
    @State private var localURL: URL?
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let localURL {
                QuickLookPreview(url: localURL)
            } else {
                ProgressView("Opening \(material.name)…")
            }
        }
        .navigationTitle(material.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            NavigationLink {
                GenerateView(preselected: [material.id ?? ""])
            } label: {
                Label("Generate", systemImage: "wand.and.stars")
            }
        }
        .task { await download() }
        .errorAlert($errorMessage)
    }

    private func download() async {
        do {
            let remote = try await MaterialService().downloadURL(for: material.storagePath)
            let (temp, _) = try await URLSession.shared.download(from: remote)
            let destination = FileManager.default.temporaryDirectory.appending(path: material.name)
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: temp, to: destination)
            localURL = destination
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct QuickLookPreview: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: QLPreviewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(url: url) }

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { url as NSURL }
    }
}
