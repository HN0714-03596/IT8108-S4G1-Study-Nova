//
//  GroupsView.swift
//  StudyNova
//
//  Groups tab (design doc Features 12 + 13):
//    - "Join a Group": type the 6-digit code or scan the QR code
//    - "Joined" groups list
//    - Faculty only: "Owned" groups + "Create Group"
//  Sprint 10 (groups), Sprint 11 (QR codes)
//

import SwiftUI

@MainActor
@Observable
final class GroupsViewModel {
    var groups: [StudyGroup] = []
    var joinCode = ""
    var isJoining = false
    var errorMessage: String?
    var joinedGroupId: String?

    func listen() async {
        do { for try await items in try GroupService().myGroupsStream() { groups = items } }
        catch { errorMessage = error.localizedDescription }
    }

    func owned(by uid: String?) -> [StudyGroup] { groups.filter { $0.ownerId == uid } }
    func joined(by uid: String?) -> [StudyGroup] { groups.filter { $0.ownerId != uid } }

    func join(_ code: String? = nil) async {
        let value = code ?? joinCode
        guard Validators.isSixDigitCode(value) else {
            errorMessage = "Group codes are 6 digits."
            return
        }
        isJoining = true
        defer { isJoining = false }
        do {
            joinedGroupId = try await GroupService().joinGroup(code: value)
            joinCode = ""
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct GroupsView: View {
    @Binding var pendingCode: String?
    @Environment(SessionStore.self) private var session
    @State private var vm = GroupsViewModel()
    @State private var showScanner = false
    @State private var showCreate = false
    @State private var selectedGroupId: String?

    var body: some View {
        NavigationSplitView {
            List(selection: $selectedGroupId) {
                Section {
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        Text("Enter the 6-digit code from your tutor or scan the group QR code.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        CodeEntryField(code: $vm.joinCode, autoFocus: false)
                            .frame(maxWidth: .infinity)
                        HStack {
                            Button {
                                Task { await vm.join() }
                            } label: {
                                Group {
                                    if vm.isJoining { ProgressView() } else { Text("Join") }
                                }
                                .frame(maxWidth: .infinity, minHeight: 36)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(!Validators.isSixDigitCode(vm.joinCode) || vm.isJoining)
                        }
                    }
                    .padding(.vertical, Spacing.s)
                } header: {
                    Text("Join a Group")
                }

                if session.role.canCreateGroups {
                    Section {
                        ForEach(vm.owned(by: session.uid)) { group in
                            NavigationLink(value: group.id ?? "") { GroupListRow(group: group, owned: true) }
                        }
                        Button { showCreate = true } label: {
                            Label("Create Group", systemImage: "plus.circle.fill")
                        }
                    } header: {
                        Text("Owned")
                    }
                }

                Section("Joined") {
                    let joined = vm.joined(by: session.uid)
                    if joined.isEmpty {
                        Text("You haven't joined any groups yet.").foregroundStyle(.secondary)
                    }
                    ForEach(joined) { group in
                        NavigationLink(value: group.id ?? "") { GroupListRow(group: group, owned: false) }
                    }
                }
            }
            .navigationTitle("Groups")
            .toolbar {
                if session.role.canCreateGroups {
                    Button("Create Group", systemImage: "plus") { showCreate = true }
                }
            }
        } detail: {
            if let selectedGroupId {
                NavigationStack { GroupSummaryView(groupId: selectedGroupId) }
                    .id(selectedGroupId)
            } else {
                ContentUnavailableView("Select a group", systemImage: "person.3",
                                       description: Text("Your course groups and shared materials appear here."))
            }
        }
        .task { await vm.listen() }
        .onChange(of: vm.joinedGroupId) { _, id in if let id { selectedGroupId = id } }
        .onChange(of: pendingCode, initial: true) { _, code in
            // Arrived from a scanned QR deep link: join straight away.
            if let code { pendingCode = nil; Task { await vm.join(code) } }
        }
        .sheet(isPresented: $showCreate) {
            CreateGroupView { newId in selectedGroupId = newId }
        }
        .errorAlert($vm.errorMessage)
    }
}

struct GroupListRow: View {
    let group: StudyGroup
    let owned: Bool
    var body: some View {
        HStack(spacing: Spacing.m) {
            Text(String(group.courseCode.prefix(2)))
                .font(.headline).foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background((owned ? Color.novaAccent : Color.novaPrimary).gradient, in: .rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text("\(group.courseCode) \(group.name)").font(.headline).lineLimit(1)
                Text(owned ? "Code \(group.code) · \(group.memberCount) members" : "\(group.ownerName) · \(group.memberCount) members")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Sprint 11 group page: the group's details, members count and (for the
/// owner) its join code. Replaced by GroupDetailView in Sprint 12.
struct GroupSummaryView: View {
    let groupId: String
    @Environment(SessionStore.self) private var session
    @State private var group: StudyGroup?
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            if let group {
                VStack(alignment: .leading, spacing: Spacing.l) {
                    NovaCard {
                        VStack(alignment: .leading, spacing: Spacing.s) {
                            Text(group.courseCode).font(.caption.weight(.semibold)).foregroundStyle(Color.novaPrimary)
                            Text(group.name).font(.title2.bold())
                            if !group.details.isEmpty { Text(group.details).foregroundStyle(.secondary) }
                            Label("\(group.ownerName) · \(group.memberCount) members", systemImage: "person.2")
                                .font(.subheadline)
                        }
                    }
                    if group.ownerId == session.uid {
                        GroupCodeCard(group: group)
                    }
                }
                .padding(Spacing.l)
            } else {
                ProgressView().padding(Spacing.xl)
            }
        }
        .navigationTitle(group?.name ?? "Group")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do { for try await value in GroupService().groupStream(groupId) { group = value } }
            catch { errorMessage = error.localizedDescription }
        }
        .errorAlert($errorMessage)
    }
}
