//
//  ScanView.swift
//  StudyNova
//
//  Document scanner: scan paper notes with the camera (or import photos),
//  reorder, rotate or remove pages, check the recognised text, then add
//  the result to the upload list as one PDF. From there it can be saved or
//  used to generate study material like any other file.
//  Sprint 19 (document scanner)
//

import SwiftUI
import PhotosUI
import VisionKit

struct ScanPage: Identifiable {
    let id = UUID()
    var image: UIImage
}

@MainActor
@Observable
final class ScanViewModel {
    var pages: [ScanPage] = []
    var name = ""
    var recognisedText: String?
    var isWorking = false
    var errorMessage: String?

    func add(_ images: [UIImage]) { pages += images.map { ScanPage(image: $0) } }

    func add(photos: [PhotosPickerItem]) async {
        for item in photos {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                add([image])
            } else {
                errorMessage = "One of the photos couldn't be opened."
            }
        }
    }

    func rotate(_ page: ScanPage) {
        guard let index = pages.firstIndex(where: { $0.id == page.id }) else { return }
        pages[index].image = ScanService.rotated(pages[index].image)
    }

    func readText() async {
        let result = await process()
        recognisedText = result.text
    }

    /// The finished PDF, ready for the upload list.
    func makeFile() async -> PickedFile? {
        let result = await process()
        guard result.data.count <= AppConfig.maxUploadBytes else {
            errorMessage = "This scan is larger than 25 MB. Remove some pages and scan them as a second file."
            return nil
        }
        return PickedFile(name: ScanService.fileName(from: name), data: result.data, contentType: "application/pdf")
    }

    private func process() async -> ScanResult {
        isWorking = true
        defer { isWorking = false }
        let images = pages.map(\.image)
        return await Task.detached(priority: .userInitiated) { ScanService.makePDF(from: images) }.value
    }
}

struct ScanView: View {
    let onDone: (PickedFile) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var vm = ScanViewModel()
    @State private var showCamera = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var openedCamera = false
    @State private var confirmDiscard = false

    private var hasCamera: Bool { VNDocumentCameraViewController.isSupported }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if hasCamera {
                        Button("Scan Pages", systemImage: "doc.viewfinder") { showCamera = true }
                    }
                    PhotosPicker(selection: $photoItems, maxSelectionCount: 20, selectionBehavior: .ordered, matching: .images) {
                        Label("Import Photos of Pages", systemImage: "photo.on.rectangle")
                    }
                } footer: {
                    if !hasCamera { Text("This device has no camera scanner, so import photos of your pages instead.") }
                }

                if !vm.pages.isEmpty {
                    Section("File name") {
                        TextField("e.g. Week 3 notes", text: $vm.name)
                    }
                    Section("Pages (\(vm.pages.count))") {
                        ForEach(vm.pages) { page in pageRow(page) }
                            .onMove { vm.pages.move(fromOffsets: $0, toOffset: $1) }
                            .onDelete { vm.pages.remove(atOffsets: $0) }
                    }
                    Section {
                        Button("Check Recognised Text", systemImage: "text.viewfinder") { Task { await vm.readText() } }
                    } footer: {
                        Text("The text is read on your device and added to the PDF, so you can search and copy it.")
                    }
                }
            }
            .disabled(vm.isWorking)
            .overlay {
                if vm.isWorking {
                    ProgressView("Reading pages…")
                        .padding(Spacing.l)
                        .background(.regularMaterial, in: .rect(cornerRadius: 16))
                }
            }
            .navigationTitle("Scan Notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if vm.pages.isEmpty { dismiss() } else { confirmDiscard = true } }
                }
                if vm.pages.count > 1 { ToolbarItem(placement: .primaryAction) { EditButton() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        Task { if let file = await vm.makeFile() { onDone(file); dismiss() } }
                    }
                    .disabled(vm.pages.isEmpty || vm.isWorking)
                }
            }
            .confirmationDialog("Discard this scan?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard Scan", role: .destructive) { dismiss() }
            }
            .fullScreenCover(isPresented: $showCamera) {
                DocumentCamera { images in
                    vm.add(images)
                    showCamera = false
                } onCancel: {
                    showCamera = false
                } onError: { error in
                    vm.errorMessage = "The camera couldn't be used. Check that Study Nova has camera access in Settings. (\(error.localizedDescription))"
                    showCamera = false
                }
                .ignoresSafeArea()
            }
            .sheet(isPresented: Binding(get: { vm.recognisedText != nil }, set: { if !$0 { vm.recognisedText = nil } })) {
                RecognisedTextView(text: vm.recognisedText ?? "")
            }
            .onChange(of: photoItems) { _, items in
                guard !items.isEmpty else { return }
                Task { await vm.add(photos: items); photoItems = [] }
            }
            .task {
                // Go straight to the camera the first time.
                guard hasCamera, !openedCamera else { return }
                openedCamera = true
                showCamera = true
            }
            .errorAlert($vm.errorMessage)
        }
    }

    private func pageRow(_ page: ScanPage) -> some View {
        let number = (vm.pages.firstIndex { $0.id == page.id } ?? 0) + 1
        return HStack(spacing: Spacing.m) {
            Image(uiImage: page.image)
                .resizable()
                .scaledToFit()
                .frame(width: 64, height: 84)
                .background(Color.novaBackground, in: .rect(cornerRadius: 6))
                .accessibilityHidden(true)
            Text("Page \(number)")
            Spacer()
            Button { vm.rotate(page) } label: {
                Image(systemName: "rotate.right").font(.title3)
                    .frame(minWidth: Spacing.minTap, minHeight: Spacing.minTap)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Rotate page \(number)")
        }
    }
}

struct RecognisedTextView: View {
    let text: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                if text.isEmpty {
                    ContentUnavailableView("No text found", systemImage: "text.viewfinder",
                                           description: Text("Try scanning again in better light. The page images are still saved."))
                } else {
                    Text(text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(Spacing.m)
                }
            }
            .navigationTitle("Recognised Text")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                if !text.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = text }
                    }
                }
            }
        }
    }
}

/// Apple's document camera: finds the page edges and straightens the photo.
struct DocumentCamera: UIViewControllerRepresentable {
    let onScan: ([UIImage]) -> Void
    let onCancel: () -> Void
    let onError: (Error) -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        private let parent: DocumentCamera
        init(_ parent: DocumentCamera) { self.parent = parent }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            parent.onScan((0..<scan.pageCount).map { scan.imageOfPage(at: $0) })
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { parent.onCancel() }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { parent.onError(error) }
    }
}

#Preview { ScanView { _ in } }
