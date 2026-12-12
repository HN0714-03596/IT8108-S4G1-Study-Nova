//
//  MaterialService.swift
//  StudyNova
//
//  Uploading course files to Firebase Storage (with progress) and keeping
//  their metadata in Firestore; reading and updating generated material.
//  Sprint 6 (uploads), Sprint 8 (flashcard progress)
//

import Foundation
import FirebaseFirestore
import FirebaseStorage
import UniformTypeIdentifiers

/// A file the user picked but hasn't uploaded yet.
struct PickedFile: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let data: Data
    let contentType: String
    var kind: FileKind { FileKind.from(fileExtension: (name as NSString).pathExtension) }
    var sizeText: String { ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file) }

    /// Reads a file returned by the document picker (security-scoped URL).
    static func load(from url: URL) throws -> PickedFile {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        guard data.count <= AppConfig.maxUploadBytes else {
            throw AppError.message("\(url.lastPathComponent) is larger than 25 MB.")
        }
        let type = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        return PickedFile(name: url.lastPathComponent, data: data, contentType: type)
    }
}

struct MaterialService {
    private let storage = Storage.storage()

    func materialsStream() throws -> AsyncThrowingStream<[StudyMaterial], Error> {
        FS.listen(FS.materials(try FS.uid).order(by: "createdAt", descending: true))
    }

    func generatedStream() throws -> AsyncThrowingStream<[GeneratedMaterial], Error> {
        FS.listen(FS.generated(try FS.uid).order(by: "createdAt", descending: true))
    }

    /// Uploads one file; `progress` reports 0...1.
    @discardableResult
    func upload(_ file: PickedFile, course: String?, progress: @escaping @Sendable (Double) -> Void) async throws -> StudyMaterial {
        let uid = try FS.uid
        let doc = FS.materials(uid).document()
        let path = "users/\(uid)/materials/\(doc.documentID)/\(file.name)"
        let ref = storage.reference(withPath: path)
        let metadata = StorageMetadata()
        metadata.contentType = file.contentType

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let task = ref.putData(file.data, metadata: metadata)
            task.observe(.progress) { snapshot in
                progress(snapshot.progress?.fractionCompleted ?? 0)
            }
            task.observe(.success) { _ in continuation.resume() }
            task.observe(.failure) { snapshot in
                continuation.resume(throwing: AppError.from(snapshot.error ?? AppError.message("Upload failed.")))
            }
        }

        let material = StudyMaterial(ownerId: uid, name: file.name, kind: file.kind, sizeBytes: file.data.count,
                                     storagePath: path, contentType: file.contentType, course: course, createdAt: Date())
        try doc.setData(from: material)
        var saved = material
        saved.id = doc.documentID
        return saved
    }

    func delete(_ material: StudyMaterial) async throws {
        guard let id = material.id else { return }
        try? await storage.reference(withPath: material.storagePath).delete()
        try await FS.materials(try FS.uid).document(id).delete()
    }

    func rename(_ material: StudyMaterial, to name: String) async throws {
        guard let id = material.id else { return }
        try await FS.materials(try FS.uid).document(id).updateData(["name": name])
    }

    func deleteGenerated(_ item: GeneratedMaterial) async throws {
        guard let id = item.id else { return }
        try await FS.generated(try FS.uid).document(id).delete()
    }

    func setKnownCards(_ ids: [String], for item: GeneratedMaterial) async throws {
        guard let id = item.id else { return }
        try await FS.generated(try FS.uid).document(id).updateData(["knownCardIds": ids])
    }

    func downloadURL(for path: String) async throws -> URL {
        try await storage.reference(withPath: path).downloadURL()
    }
}
