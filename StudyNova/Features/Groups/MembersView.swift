//
//  MembersView.swift
//  StudyNova
//
//  Members list split into Faculty and Students with search, plus the
//  member profile (design doc Feature 17: name, role, joined date, quiz
//  statistics and trophies). Faculty can remove a student.
//  Sprint 12 (members + profiles)
//

import SwiftUI
import FirebaseFirestore

struct MembersView: View {
    let groupId: String
    let canManage: Bool
    @State private var members: [GroupMember] = []
    @State private var search = ""
    @State private var toRemove: GroupMember?
    @State private var errorMessage: String?

    private var filtered: [GroupMember] {
        search.isEmpty ? members : members.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        List {
            section("Faculty", filtered.filter { $0.role == .faculty })
            section("Students", filtered.filter { $0.role != .faculty })
        }
        .searchable(text: $search, prompt: "Search members")
        .navigationTitle("Members")
        .task {
            do { for try await items in GroupService().membersStream(groupId) { members = items } }
            catch { errorMessage = error.localizedDescription }
        }
        .confirmationDialog("Remove \(toRemove?.name ?? "")?", isPresented: Binding(get: { toRemove != nil }, set: { if !$0 { toRemove = nil } }),
                            titleVisibility: .visible) {
            Button("Remove from Group", role: .destructive) {
                guard let member = toRemove, let id = member.id else { return }
                Task {
                    do { try await GroupService().removeMember(id, from: groupId) }
                    catch { errorMessage = error.localizedDescription }
                }
            }
        }
        .errorAlert($errorMessage)
    }

    @ViewBuilder
    private func section(_ title: String, _ list: [GroupMember]) -> some View {
        if !list.isEmpty {
            Section("\(title) (\(list.count))") {
                ForEach(list) { member in
                    NavigationLink {
                        MemberProfileView(member: member)
                    } label: {
                        HStack(spacing: Spacing.m) {
                            AvatarView(name: member.name, size: 40, color: member.role.color)
                            VStack(alignment: .leading) {
                                Text(member.name).font(.headline)
                                Text("\(member.quizzesTaken) quizzes · avg \(Int(member.averageScore * 100))%")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .swipeActions {
                        if canManage && member.role != .faculty {
                            Button("Remove", systemImage: "person.badge.minus", role: .destructive) { toRemove = member }
                        }
                    }
                }
            }
        }
    }
}

struct MemberProfileView: View {
    let member: GroupMember
    @State private var trophyIds: [String] = []

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.l) {
                AvatarView(name: member.name, size: 96, color: member.role.color)
                VStack(spacing: Spacing.xs) {
                    Text(member.name).font(.title.bold())
                    RoleBadge(role: member.role)
                    Text("Joined \(member.joinedAt.formatted(date: .abbreviated, time: .omitted))")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                HStack(spacing: Spacing.m) {
                    StatTile(value: "\(member.quizzesTaken)", label: "Quizzes")
                    StatTile(value: "\(Int(member.averageScore * 100))%", label: "Average")
                    StatTile(value: "\(trophyIds.count)", label: "Trophies")
                }
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text("Trophies").font(.headline)
                    TrophyGrid(earnedIds: Set(trophyIds))
                }
            }
            .padding(Spacing.l)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(member.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // users/{uid} is private (email, phone). The server keeps a
            // public copy with only name, role and trophies in publicProfiles.
            if let id = member.id,
               let profile = try? await FS.db.collection("publicProfiles").document(id).getDocument(as: PublicProfile.self) {
                trophyIds = profile.trophyIDs
            }
        }
    }
}

/// publicProfiles/{uid}: written only by Cloud Functions.
struct PublicProfile: Decodable {
    var name: String = ""
    var trophyIDs: [String] = []
}

struct StatTile: View {
    let value: String, label: String
    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(.title2.bold().monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.m)
        .background(Color.novaCard, in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

struct TrophyGrid: View {
    let earnedIds: Set<String>
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: Spacing.m)], spacing: Spacing.m) {
            ForEach(Trophy.all) { trophy in
                let earned = earnedIds.contains(trophy.id)
                VStack(spacing: Spacing.xs) {
                    Image(systemName: trophy.icon).font(.title)
                        .foregroundStyle(earned ? trophy.color : .secondary)
                        .frame(width: 56, height: 56)
                        .background((earned ? trophy.color : .secondary).opacity(0.15), in: .circle)
                    Text(trophy.title).font(.caption.weight(.semibold)).multilineTextAlignment(.center)
                }
                .opacity(earned ? 1 : 0.45)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(trophy.title), \(earned ? "earned" : "locked"). \(trophy.detail)")
            }
        }
    }
}
