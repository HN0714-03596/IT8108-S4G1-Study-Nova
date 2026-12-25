//
//  UploadView.swift
//  StudyNova
//
//  Upload Files (design doc Feature 5): pick one or more files (Files app)
//  or photos, or scan paper notes (Sprint 19), remove any with its X
//  button, then "Save" (upload only) or "Generate" (upload, then go
//  straight to the Generate screen).
//  Shows per-file upload progress.
//  Sprint 6 (uploads)
//

import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

@MainActor
@Observable
final class UploadViewModel {
    var picked: [PickedFile] = []
    var progress: [UUID: Double] = [:]
    var course = ""
    var isUploading = false
    var errorMessage: String?
    var uploadedIds: [String] = []

    static let allowedTypes: [UTType] = [.pdf, .presentation, .plainText, .rtf, .image,
                                         UTType("org.openxmlformats.wordprocessingml.document") ?? .data,
                                         UTType("org.openxmlformats.presentationml.presentation") ?? .data]

    func add(urls: [URL]) {
        for url in urls {
            do { picked.append(try PickedFile.load(from: url)) }
            catch { errorMessage = error.localizedDescription }
        }
    }

    func add(photos: [PhotosPickerItem]) async {
        for (index, item) in photos.enumerated() {
            // Photos may be HEIC; convert to JPEG so the AI can read them.
            if let data = try? await item.loadTransferable(type: Data.self),
               let jpeg = UIImage(data: data)?.jpegData(compressionQuality: 0.8) {
                picked.append(PickedFile(name: "Photo \(index + 1).jpg", data: jpeg, contentType: "image/jpeg"))
            }
        }
    }

    func remove(_ file: PickedFile) { picked.removeAll { $0.id == file.id } }

    /// Uploads every file; returns true when all succeeded.
    func uploadAll() async -> Bool {
        isUploading = true
        defer { isUploading = false }
        uploadedIds = []
        let service = MaterialService()
        for file in picked {
            do {
                let saved = try await service.upload(file, course: course.isEmpty ? nil : course) { value in
                    Task { @MainActor in self.progress[file.id] = value }
                }
                if let id = saved.id { uploadedIds.append(id) }
            } catch {
                errorMessage = error.localizedDescription
                return false
            }
        }
        picked = []
        return true
    }
}

struct UploadView: View {
    var onGenerate: (([String]) -> Void)? = nil
    @State private var vm = UploadViewModel()
    @State private var showFileImporter = false
    @State private var showScanner = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var goGenerate = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                Button { showFileImporter = true } label: {
                    VStack(spacing: Spacing.s) {
                        Image(systemName: "arrow.up.doc.fill").font(.largeTitle).foregroundStyle(Color.novaPrimary)
                        Text("Add study materials").font(.headline)
                        Text("PDF, PowerPoint, Word, text or images · up to 25 MB each")
                            .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Spacing.l)
                }
                .buttonStyle(.plain)

                HStack {
                    Button("Files", systemImage: "folder") { showFileImporter = true }
                    Spacer()
                    Button("Scan", systemImage: "doc.viewfinder") { showScanner = true }
                    Spacer()
                    PhotosPicker(selection: $photoItems, maxSelectionCount: 10, matching: .images) {
                        Label("Photos", systemImage: "photo.on.rectangle")
                    }
                }
                .buttonStyle(.bordered)
            }

            Section("Course (optional)") {
                TextField("e.g. IT8108 Mobile Programming", text: $vm.course)
            }

            if !vm.picked.isEmpty {
                Section("Selected Files (\(vm.picked.count))") {
                    ForEach(vm.picked) { file in
                        HStack(spacing: Spacing.m) {
                            Image(systemName: file.kind.icon).foregroundStyle(file.kind.color).font(.title3)
                            VStack(alignment: .leading) {
                                Text(file.name).lineLimit(1)
                                if let p = vm.progress[file.id], vm.isUploading {
                                    ProgressView(value: p)
                                } else {
                                    Text(file.sizeText).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Button { vm.remove(file) } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                                    .frame(minWidth: Spacing.minTap, minHeight: Spacing.minTap)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(file.name)")
                            .disabled(vm.isUploading)
                        }
                    }
                }
            }
        }
        .navigationTitle("Upload Files")
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: Spacing.m) {
                SecondaryButton(title: "Save") {
                    Task { if await vm.uploadAll() { dismiss() } }
                }
                PrimaryButton(title: "Generate", systemImage: "wand.and.stars", isLoading: vm.isUploading) {
                    Task { if await vm.uploadAll() { goGenerate = true } }
                }
            }
            .disabled(vm.picked.isEmpty || vm.isUploading)
            .padding(Spacing.m)
            .readableWidth()
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: UploadViewModel.allowedTypes,
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { vm.add(urls: urls) }
        }
        .fullScreenCover(isPresented: $showScanner) {
            ScanView { file in vm.picked.append(file) }
        }
        .onChange(of: photoItems) { _, items in
            Task { await vm.add(photos: items); photoItems = [] }
        }
        .navigationDestination(isPresented: $goGenerate) {
            GenerateView(preselected: Set(vm.uploadedIds))
        }
        .errorAlert($vm.errorMessage)
    }
}
