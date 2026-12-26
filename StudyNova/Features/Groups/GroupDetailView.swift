//
//  GroupDetailView.swift
//  StudyNova
//
//  Group page (design doc Feature 14): the group's shared materials
//  grouped by week with a week filter. Faculty use the options menu to
//  share materials, show the join code/QR, view members, edit or delete
//  the group. Students can view materials, see members and leave.
//  Sprint 12 (group page + members), Sprint 20 (assignments link)
//

import SwiftUI

@MainActor
@Observable
final class GroupDetailViewModel {
    let groupId: String
    var group: StudyGroup?
    var materials: [GroupMaterial] = []
    var weekFilter: Int?
    var errorMessage: String?

    init(groupId: String) { self.groupId = groupId }

    var weeks: [Int] { Array(Set(materials.map(\.week))).sorted(by: >) }
    var visibleWeeks: [Int] { weekFilter.map { [$0] } ?? weeks }
    func materials(in week: Int) -> [GroupMaterial] { materials.filter { $0.week == week } }

    func listen() async {
        await withTaskGroup(of: Void.self) { tasks in
            tasks.addTask { await self.listenGroup() }
            tasks.addTask { await self.listenMaterials() }
        }
    }

    private func listenGroup() async {
        do { for try await g in GroupService().groupStream(groupId) { group = g } }
        catch { errorMessage = error.localizedDescription }
    }

    private func listenMaterials() async {
        do { for try await items in GroupService().materialsStream(groupId) { materials = items } }
        catch { errorMessage = error.localizedDescription }
    }

    func delete() async -> Bool {
        do { try await GroupService().deleteGroup(groupId); return true }
        catch { errorMessage = error.localizedDescription; return false }
    }

    func leave() async -> Bool {
        do { try await GroupService().leaveGroup(groupId); return true }
        catch { errorMessage = error.localizedDescription; return false }
    }
}

struct GroupDetailView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var vm: GroupDetailViewModel
    @State private var showCode = false
    @State private var showShare = false
    @State private var showEdit = false
    @State private var confirmDelete = false
    @State private var confirmLeave = false

    init(groupId: String) { _vm = State(initialValue: GroupDetailViewModel(groupId: groupId)) }

    private var isOwner: Bool { vm.group?.ownerId == session.uid }

    var body: some View {
        List {
            if let group = vm.group {
                Section {
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        Text(group.courseCode).font(.caption.weight(.bold)).foregroundStyle(Color.novaPrimary)
                        Text(group.name).font(.title2.bold())
                        if !group.details.isEmpty { Text(group.details).foregroundStyle(.secondary) }
                        HStack(spacing: Spacing.m) {
                            Label(group.ownerName, systemImage: "person.fill.checkmark")
                            Label("\(group.memberCount)", systemImage: "person.3.fill")
                                .accessibilityLabel("\(group.memberCount) members")
                        }
                        .font(.subheadline).foregroundStyle(.secondary)
                    }
                    NavigationLink {
                        MembersView(groupId: vm.groupId, canManage: isOwner)
                    } label: {
                        Label("Members", systemImage: "person.2")
                    }
                    NavigationLink {
                        AssignmentsView(groupId: vm.groupId, courseCode: group.courseCode, isOwner: isOwner)
                    } label: {
                        Label("Assignments", systemImage: "list.clipboard")
                    }
                    if isOwner {
                        Button { showCode = true } label: { Label("Show join code & QR", systemImage: "qrcode") }
                    }
                }
            }

            if vm.materials.isEmpty {
                ContentUnavailableView("No materials yet", systemImage: "folder",
                                       description: Text(isOwner ? "Share lecture files or generated quizzes with your students." : "Your tutor hasn't shared any materials yet."))
            }

            ForEach(vm.visibleWeeks, id: \.self) { week in
                Section("Week \(week)") {
                    ForEach(vm.materials(in: week)) { item in
                        if let generatedId = item.generatedId {
                            NavigationLink {
                                SharedMaterialView(groupId: vm.groupId, generatedId: generatedId)
                            } label: {
                                GroupMaterialRow(item: item)
                            }
                        } else {
                            GroupMaterialRow(item: item)
                        }
                    }
                }
            }
        }
        .navigationTitle(vm.group?.courseCode ?? "Group")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Menu {
                    Picker("Week", selection: $vm.weekFilter) {
                        Text("All weeks").tag(Int?.none)
                        ForEach(vm.weeks, id: \.self) { Text("Week \($0)").tag(Int?.some($0)) }
                    }
                } label: {
                    Label("Filter by week", systemImage: "line.3.horizontal.decrease.circle")
                }

                Menu {
                    if isOwner {
                        Button("Share Material", systemImage: "plus") { showShare = true }
                        Button("Join Code & QR", systemImage: "qrcode") { showCode = true }
                        Button("Edit Group", systemImage: "pencil") { showEdit = true }
                        Button("Delete Group", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    } else {
                        Button("Leave Group", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { confirmLeave = true }
                    }
                } label: {
                    Label("Options", systemImage: "ellipsis.circle")
                }
            }
        }
        .task { await vm.listen() }
        .sheet(isPresented: $showCode) {
            if let group = vm.group {
                NavigationStack {
                    GroupCodeCard(group: group).padding(Spacing.l)
                        .toolbar { Button("Done") { showCode = false } }
                }
                .presentationDetents([.large])
            }
        }
        .sheet(isPresented: $showShare) { ShareToGroupView(groupId: vm.groupId) }
        .sheet(isPresented: $showEdit) {
            if let group = vm.group { EditGroupView(group: group) }
        }
        .confirmationDialog("Delete this group?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Group", role: .destructive) { Task { if await vm.delete() { dismiss() } } }
        } message: {
            Text("All members will lose access to its materials. This can't be undone.")
        }
        .confirmationDialog("Leave this group?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Leave Group", role: .destructive) { Task { if await vm.leave() { dismiss() } } }
        }
        .errorAlert($vm.errorMessage)
    }
}

struct GroupMaterialRow: View {
    let item: GroupMaterial
    @State private var url: URL?

    var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: item.generatedId == nil ? item.kind.icon : "sparkles")
                .foregroundStyle(item.kind.color).font(.title3).frame(width: 32)
            VStack(alignment: .leading) {
                Text(item.name).lineLimit(1)
                Text(item.createdAt.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let url {
                Link(destination: url) { Image(systemName: "arrow.down.circle").font(.title3) }
                    .accessibilityLabel("Open \(item.name)")
            }
        }
        .task {
            if item.generatedId == nil { url = try? await MaterialService().downloadURL(for: item.storagePath) }
        }
    }
}

/// Loads a shared summary, flashcard set or quiz and opens it.
struct SharedMaterialView: View {
    let groupId: String
    let generatedId: String
    @State private var item: GeneratedMaterial?
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let item {
                GeneratedMaterialView(item: item)
            } else if let errorMessage {
                ContentUnavailableView("Couldn't open this material", systemImage: "exclamationmark.triangle",
                                       description: Text(errorMessage))
            } else {
                ProgressView()
            }
        }
        .task {
            guard item == nil else { return }
            do { item = try await GroupService().sharedMaterial(generatedId, in: groupId) }
            catch { errorMessage = error.localizedDescription }
        }
    }
}

/// Faculty picks one of their uploaded files or generated items to share.
struct ShareToGroupView: View {
    let groupId: String
    @Environment(\.dismiss) private var dismiss
    @State private var materials: [StudyMaterial] = []
    @State private var generated: [GeneratedMaterial] = []
    @State private var week = 1
    @State private var sharing: String?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section { Stepper("Week \(week)", value: $week, in: 1...16) }
                Section("Your files") {
                    ForEach(materials) { m in
                        shareRow(title: m.name, icon: m.kind.icon, color: m.kind.color, id: m.id ?? "") {
                            try await GroupService().share(m, week: week, to: groupId)
                        }
                    }
                }
                Section("Generated") {
                    ForEach(generated) { g in
                        shareRow(title: g.title, icon: g.type.icon, color: g.type.color, id: g.id ?? "") {
                            try await GroupService().shareGenerated(g, week: week, to: groupId)
                        }
                    }
                }
            }
            .navigationTitle("Share Material")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .task {
                // Take the first snapshot of each list; no need to keep listening here.
                do {
                    for try await items in try MaterialService().materialsStream() { materials = items; break }
                    for try await items in try MaterialService().generatedStream() { generated = items; break }
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            .errorAlert($errorMessage)
        }
    }

    private func shareRow(title: String, icon: String, color: Color, id: String, action: @escaping () async throws -> Void) -> some View {
        Button {
            sharing = id
            Task {
                do { try await action(); UINotificationFeedbackGenerator().notificationOccurred(.success) }
                catch { errorMessage = error.localizedDescription }
                sharing = nil
            }
        } label: {
            HStack {
                Label(title, systemImage: icon).foregroundStyle(.primary)
                Spacer()
                if sharing == id { ProgressView() } else { Image(systemName: "square.and.arrow.up").foregroundStyle(color) }
            }
        }
        .disabled(sharing != nil)
    }
}

struct EditGroupView: View {
    let group: StudyGroup
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var details = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Group name", text: $name)
                TextField("Description", text: $details, axis: .vertical).lineLimit(3...6)
            }
            .navigationTitle("Edit Group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            do { try await GroupService().updateGroup(group.id ?? "", name: name.trimmed, details: details.trimmed); dismiss() }
                            catch { errorMessage = error.localizedDescription }
                        }
                    }
                    .disabled(name.trimmed.count < 3)
                }
            }
            .onAppear { name = group.name; details = group.details }
            .errorAlert($errorMessage)
        }
    }
}
