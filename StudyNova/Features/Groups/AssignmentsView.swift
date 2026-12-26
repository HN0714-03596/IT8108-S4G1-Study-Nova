//
//  AssignmentsView.swift
//  StudyNova
//
//  A group's assignments, split into To do / Upcoming and Past. The owner
//  adds, edits and deletes them; students see whether they have finished.
//  Sprint 20 (group assignments)
//

import SwiftUI

struct AssignmentsView: View {
    let groupId: String
    let courseCode: String
    let isOwner: Bool

    @State private var assignments: [GroupAssignment] = []
    @State private var isLoading = true
    @State private var showNew = false
    @State private var errorMessage: String?

    private var upcoming: [GroupAssignment] { assignments.filter { !$0.isOverdue() } }
    private var past: [GroupAssignment] { assignments.filter { $0.isOverdue() }.reversed() }

    var body: some View {
        List {
            if !upcoming.isEmpty { section("Upcoming", upcoming) }
            if !past.isEmpty { section("Past", past) }
        }
        .overlay {
            if isLoading {
                ProgressView()
            } else if assignments.isEmpty {
                ContentUnavailableView("No assignments", systemImage: "list.clipboard",
                                       description: Text(isOwner ? "Tap + to set the first assignment for this group." : "Your tutor hasn't set any assignments yet."))
            }
        }
        .navigationTitle("Assignments")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isOwner {
                ToolbarItem(placement: .primaryAction) {
                    Button("New Assignment", systemImage: "plus") { showNew = true }
                }
            }
        }
        .sheet(isPresented: $showNew) { AssignmentEditorView(groupId: groupId, assignment: nil) }
        .task {
            do {
                for try await items in AssignmentService(groupId: groupId).assignmentsStream() {
                    assignments = items
                    isLoading = false
                }
            } catch {
                isLoading = false
                errorMessage = error.localizedDescription
            }
        }
        .errorAlert($errorMessage)
    }

    private func section(_ title: String, _ items: [GroupAssignment]) -> some View {
        Section(title) {
            ForEach(items) { item in
                NavigationLink {
                    AssignmentDetailView(groupId: groupId, courseCode: courseCode, isOwner: isOwner, assignment: item)
                } label: {
                    AssignmentRow(groupId: groupId, assignment: item, isOwner: isOwner)
                }
            }
        }
    }
}

struct AssignmentRow: View {
    let groupId: String
    let assignment: GroupAssignment
    let isOwner: Bool
    @State private var doneCount: Int?
    @State private var mine: AssignmentSubmission?

    private var status: (text: String, icon: String, color: Color) {
        if isOwner { return ("\(doneCount ?? 0) done", "person.2.fill", .novaPrimary) }
        if let mine { return mine.isLate(for: assignment) ? ("Done late", "checkmark.circle.fill", .novaWarning) : ("Done", "checkmark.circle.fill", .novaSuccess) }
        return assignment.isOverdue() ? ("Overdue", "exclamationmark.circle.fill", .novaDanger) : ("To do", "circle", .secondary)
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(assignment.title).font(.headline).lineLimit(2)
                Text("Due \(assignment.dueAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Label(status.text, systemImage: status.icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(status.color)
        }
        .accessibilityElement(children: .combine)
        .task(id: assignment.id) { await listen() }
    }

    /// The list still works if a status can't be loaded, so errors are not shown here.
    private func listen() async {
        guard let id = assignment.id else { return }
        let service = AssignmentService(groupId: groupId)
        do {
            if isOwner {
                for try await items in service.submissionsStream(id) { doneCount = items.count }
            } else {
                for try await item in try service.mySubmissionStream(id) { mine = item }
            }
        } catch {}
    }
}

/// Create or edit an assignment (group owner only).
struct AssignmentEditorView: View {
    let groupId: String
    let assignment: GroupAssignment?
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var details: String
    @State private var dueAt: Date
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(groupId: String, assignment: GroupAssignment?) {
        self.groupId = groupId
        self.assignment = assignment
        let calendar = Calendar.current
        // New assignments are due in a week at 23:59 unless changed.
        let nextWeek = calendar.date(byAdding: .day, value: 7, to: Date()) ?? Date()
        let defaultDue = calendar.date(bySettingHour: 23, minute: 59, second: 0, of: nextWeek) ?? nextWeek
        _title = State(initialValue: assignment?.title ?? "")
        _details = State(initialValue: assignment?.details ?? "")
        _dueAt = State(initialValue: assignment?.dueAt ?? defaultDue)
    }

    private var problem: String? {
        if title.trimmed.count > 120 { return "The title can be up to 120 characters." }
        if details.trimmed.count > 2000 { return "The instructions can be up to 2000 characters." }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Title, e.g. Lab 3 report", text: $title) }
                Section("Instructions") {
                    TextField("What should students do?", text: $details, axis: .vertical).lineLimit(4...12)
                }
                Section {
                    DatePicker("Due", selection: $dueAt)
                } footer: {
                    if let problem { Text(problem).foregroundStyle(Color.novaDanger) }
                }
            }
            .navigationTitle(assignment == nil ? "New Assignment" : "Edit Assignment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(assignment == nil ? "Post" : "Save") { save() }
                        .disabled(title.trimmed.isEmpty || problem != nil || isSaving)
                }
            }
            .errorAlert($errorMessage)
        }
    }

    private func save() {
        isSaving = true
        Task {
            do {
                try await AssignmentService(groupId: groupId).save(id: assignment?.id, title: title.trimmed, details: details.trimmed, dueAt: dueAt)
                dismiss()
            } catch { errorMessage = error.localizedDescription }
            isSaving = false
        }
    }
}
