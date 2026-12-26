//
//  AssignmentDetailView.swift
//  StudyNova
//
//  One assignment. Students mark it done with an optional note and can add
//  the due date to their planner. The owner sees who has finished, who
//  hasn't and who was late, all updating live.
//  Sprint 20 (group assignments)
//

import SwiftUI

@MainActor
@Observable
final class AssignmentDetailViewModel {
    let service: AssignmentService
    let isOwner: Bool
    var assignment: GroupAssignment
    var members: [GroupMember] = []
    var submissions: [AssignmentSubmission] = []
    var mine: AssignmentSubmission?
    var isDeleted = false
    var isWorking = false
    var addedToPlanner = false
    /// Goes up when the student marks it done; the screen plays a haptic for it.
    var markedDoneCount = 0
    var errorMessage: String?

    init(groupId: String, assignment: GroupAssignment, isOwner: Bool) {
        service = AssignmentService(groupId: groupId)
        self.assignment = assignment
        self.isOwner = isOwner
    }

    private var id: String { assignment.id ?? "" }
    var progress: AssignmentProgress {
        AssignmentProgress(members: members, submissions: submissions, ownerId: assignment.createdBy)
    }

    func listen() async {
        guard assignment.id != nil else { return }
        await withTaskGroup(of: Void.self) { tasks in
            tasks.addTask { await self.listenAssignment() }
            if isOwner {
                tasks.addTask { await self.listenMembers() }
                tasks.addTask { await self.listenSubmissions() }
            } else {
                tasks.addTask { await self.listenMine() }
            }
        }
    }

    private func listenAssignment() async {
        do {
            for try await item in service.assignmentStream(id) {
                if let item { assignment = item } else { isDeleted = true }
            }
        } catch { errorMessage = error.localizedDescription }
    }
    private func listenMembers() async {
        do { for try await items in GroupService().membersStream(service.groupId) { members = items } }
        catch { errorMessage = error.localizedDescription }
    }
    private func listenSubmissions() async {
        do { for try await items in service.submissionsStream(id) { submissions = items } }
        catch { errorMessage = error.localizedDescription }
    }
    private func listenMine() async {
        do { for try await item in try service.mySubmissionStream(id) { mine = item } }
        catch { errorMessage = error.localizedDescription }
    }

    func markDone(note: String) async {
        await run {
            try await self.service.markDone(self.id, note: String(note.trimmed.prefix(500)))
            self.markedDoneCount += 1
        }
    }
    func undo() async { await run { try await self.service.undo(self.id) } }
    func delete() async { await run { try await self.service.delete(self.id) } }

    /// Uses the assignment's id, so adding it twice updates the same event.
    func addToPlanner(courseCode: String) async {
        _ = await ReminderService.requestPermission()
        let event = StudyEvent(title: assignment.title, kind: .deadline, course: courseCode, startsAt: assignment.dueAt, durationMinutes: 0,
                               notes: assignment.details, reminderMinutes: 1440, isDone: false, createdAt: Date())
        do { try PlannerService().save(event, id: "assignment-\(id)"); addedToPlanner = true }
        catch { errorMessage = error.localizedDescription }
    }

    private func run(_ action: () async throws -> Void) async {
        isWorking = true
        defer { isWorking = false }
        do { try await action() } catch { errorMessage = error.localizedDescription }
    }
}

struct AssignmentDetailView: View {
    let groupId: String
    let courseCode: String
    @Environment(\.dismiss) private var dismiss
    @State private var vm: AssignmentDetailViewModel
    @State private var note = ""
    @State private var showEdit = false
    @State private var confirmDelete = false

    init(groupId: String, courseCode: String, isOwner: Bool, assignment: GroupAssignment) {
        self.groupId = groupId
        self.courseCode = courseCode
        _vm = State(initialValue: AssignmentDetailViewModel(groupId: groupId, assignment: assignment, isOwner: isOwner))
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text(vm.assignment.title).font(.title2.bold())
                    Label("Due \(vm.assignment.dueAt.formatted(date: .complete, time: .shortened))", systemImage: "calendar.badge.clock")
                        .font(.subheadline)
                        .foregroundStyle(vm.assignment.isOverdue() ? Color.novaDanger : .secondary)
                    if !vm.assignment.details.isEmpty { Text(vm.assignment.details).textSelection(.enabled) }
                }
            }
            if vm.isOwner { ownerSections } else { studentSections }
        }
        .navigationTitle("Assignment")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if vm.isOwner {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Edit", systemImage: "pencil") { showEdit = true }
                        Button("Delete", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    } label: {
                        Label("Options", systemImage: "ellipsis.circle")
                    }
                }
            }
        }
        .sheet(isPresented: $showEdit) { AssignmentEditorView(groupId: groupId, assignment: vm.assignment) }
        .confirmationDialog("Delete this assignment?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Assignment", role: .destructive) { Task { await vm.delete() } }
        } message: {
            Text("Everyone's progress on it is deleted too. This can't be undone.")
        }
        .task { await vm.listen() }
        .onChange(of: vm.isDeleted) { _, deleted in if deleted { dismiss() } }
        .sensoryFeedback(.success, trigger: vm.markedDoneCount)
        .errorAlert($vm.errorMessage)
    }

    // MARK: Student

    @ViewBuilder
    private var studentSections: some View {
        if let mine = vm.mine {
            let late = mine.isLate(for: vm.assignment)
            Section("Your work") {
                Label(late ? "Done, after the due date" : "Done on time", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(late ? Color.novaWarning : Color.novaSuccess)
                if let date = mine.completedAt {
                    LabeledContent("Finished", value: date.formatted(date: .abbreviated, time: .shortened))
                }
                if !mine.note.isEmpty { Text(mine.note) }
                Button("Mark as Not Done", role: .destructive) { Task { await vm.undo() } }.disabled(vm.isWorking)
            }
        } else {
            Section {
                TextField("Note to your tutor (optional)", text: $note, axis: .vertical).lineLimit(2...5)
                Button("Mark as Done", systemImage: "checkmark.circle") { Task { await vm.markDone(note: note) } }
                    .disabled(vm.isWorking)
            } header: {
                Text("Your work")
            } footer: {
                Text("Your tutor sees when you finished and your note.")
            }
            Section {
                Button(vm.addedToPlanner ? "Added to Planner" : "Add to Planner",
                       systemImage: vm.addedToPlanner ? "calendar.badge.checkmark" : "calendar.badge.plus") {
                    Task { await vm.addToPlanner(courseCode: courseCode) }
                }
                .disabled(vm.addedToPlanner)
            } footer: {
                Text("Adds the due date to your study planner with a reminder 1 day before.")
            }
        }
    }

    // MARK: Group owner

    @ViewBuilder
    private var ownerSections: some View {
        let progress = vm.progress
        Section("Progress") {
            if progress.total == 0 {
                Text("No students have joined this group yet.").foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text("\(progress.done.count) of \(progress.total) finished").font(.headline)
                    ProgressView(value: progress.fraction).tint(Color.novaSuccess)
                }
                .accessibilityElement(children: .combine)
            }
        }
        if !progress.done.isEmpty {
            Section("Done") { ForEach(progress.done) { entryRow($0) } }
        }
        if !progress.waiting.isEmpty {
            Section("Not done yet") { ForEach(progress.waiting) { entryRow($0) } }
        }
    }

    private func entryRow(_ entry: AssignmentProgress.Entry) -> some View {
        HStack(spacing: Spacing.m) {
            AvatarView(name: entry.member.name, size: 36, color: entry.member.role.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.member.name)
                if let submission = entry.submission {
                    if let date = submission.completedAt {
                        Text(date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                    }
                    if !submission.note.isEmpty { Text(submission.note).font(.subheadline) }
                }
            }
            Spacer()
            if let submission = entry.submission, submission.isLate(for: vm.assignment) {
                Text("Late").font(.caption.weight(.semibold)).foregroundStyle(Color.novaWarning)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
