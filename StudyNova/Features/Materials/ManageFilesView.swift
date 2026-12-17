//
//  ManageFilesView.swift
//  StudyNova
//
//  Lists the user's uploaded files with preview, rename (swipe) and delete.
//  Reached from Home's "See all" and, from Sprint 16, from Profile.
//  Sprint 7 (uploading materials)
//

import SwiftUI

struct ManageFilesView: View {
    @State private var materials: [StudyMaterial] = []
    @State private var renaming: StudyMaterial?
    @State private var newName = ""
    @State private var errorMessage: String?

    var body: some View {
        List {
            ForEach(materials) { m in
                NavigationLink { MaterialPreviewView(material: m) } label: {
                    Label {
                        VStack(alignment: .leading) {
                            Text(m.name).lineLimit(1)
                            Text("\(m.sizeText) · \(m.createdAt.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    } icon: { Image(systemName: m.kind.icon).foregroundStyle(m.kind.color) }
                }
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        Task {
                            do { try await MaterialService().delete(m) } catch { errorMessage = error.localizedDescription }
                        }
                    }
                    Button("Rename", systemImage: "pencil") { newName = m.name; renaming = m }.tint(.orange)
                }
            }
        }
        .overlay { if materials.isEmpty { ContentUnavailableView("No uploaded files", systemImage: "folder") } }
        .navigationTitle("Uploaded Files")
        .toolbar { NavigationLink { UploadView() } label: { Label("Upload", systemImage: "plus") } }
        .task {
            do { for try await items in try MaterialService().materialsStream() { materials = items } }
            catch { errorMessage = error.localizedDescription }
        }
        .alert("Rename file", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Save") {
                if let m = renaming { Task { try? await MaterialService().rename(m, to: newName.trimmed) } }
            }
            Button("Cancel", role: .cancel) {}
        }
        .errorAlert($errorMessage)
    }
}
