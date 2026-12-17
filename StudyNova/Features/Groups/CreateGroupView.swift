//
//  CreateGroupView.swift
//  StudyNova
//
//  Faculty create a group (design doc Feature 13). The server makes a
//  unique 6-digit code; afterwards the code and its QR code are shown so
//  the tutor can put them on the projector or share them.
//  Sprint 10 (groups), Sprint 11 (QR)
//

import SwiftUI
import FirebaseFirestore

@Observable
final class CreateGroupViewModel {
    var name = ""
    var courseCode = ""
    var details = ""
    var isSaving = false
    var errorMessage: String?
    var created: StudyGroup?

    var canSave: Bool { name.trimmed.count >= 3 && courseCode.trimmed.count >= 3 && !isSaving }

    func create() async {
        isSaving = true
        defer { isSaving = false }
        do {
            let id = try await GroupService().createGroup(name: name.trimmed, courseCode: courseCode.trimmed.uppercased(), details: details.trimmed)
            created = try await FS.groups.document(id).getDocument(as: StudyGroup.self)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct CreateGroupView: View {
    var onCreated: (String) -> Void
    @State private var vm = CreateGroupViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if let group = vm.created {
                    GroupCodeCard(group: group)
                        .padding(Spacing.l)
                        .frame(maxHeight: .infinity, alignment: .top)
                } else {
                    Form {
                        Section {
                            TextField("Course code (e.g. IT8108)", text: $vm.courseCode)
                                .textInputAutocapitalization(.characters)
                            TextField("Group name (e.g. Mobile Programming)", text: $vm.name)
                        }
                        Section("Description") {
                            TextField("Section, semester, notes for students…", text: $vm.details, axis: .vertical)
                                .lineLimit(3...6)
                        }
                    }
                }
            }
            .navigationTitle(vm.created == nil ? "Create Group" : "Group Created")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let group = vm.created {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { onCreated(group.id ?? ""); dismiss() }
                    }
                } else {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Create") { Task { await vm.create() } }
                            .disabled(!vm.canSave)
                    }
                }
            }
            .overlay { if vm.isSaving { ProgressView() } }
            .errorAlert($vm.errorMessage)
        }
    }
}

/// The 6-digit code (+ QR code from Sprint 12) for a group, with a share button.
struct GroupCodeCard: View {
    let group: StudyGroup

    var body: some View {
        VStack(spacing: Spacing.l) {
            Text("\(group.courseCode) \(group.name)").font(.title2.bold()).multilineTextAlignment(.center)
            QRCodeView(text: group.joinURL.absoluteString)
                .frame(width: 220, height: 220)
                .accessibilityLabel("QR code to join \(group.name)")
            VStack(spacing: Spacing.xs) {
                Text("Group code").font(.subheadline).foregroundStyle(.secondary)
                Text(group.code.map(String.init).joined(separator: " "))
                    .font(.system(.largeTitle, design: .rounded).monospacedDigit().bold())
                    .accessibilityLabel("Code \(group.code.map(String.init).joined(separator: " "))")
            }
            ShareLink(item: group.joinURL,
                      subject: Text("Join \(group.name) on Study Nova"),
                      message: Text("Join my Study Nova group with code \(group.code)")) {
                Label("Share Code", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, minHeight: Spacing.minTap)
            }
            .buttonStyle(.borderedProminent)
        }
        .readableWidth()
    }
}
