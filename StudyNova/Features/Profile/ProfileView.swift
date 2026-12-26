//
//  ProfileView.swift
//  StudyNova
//
//  User Center & Settings (design doc Feature 16): profile header,
//  Edit Profile, Quiz History, Achievements, Dark Mode, Send Feedback,
//  Manage Uploaded Files, Manage AI Chat History, Log Out, Delete Account.
//  Sprint 16 (user center & settings)
//

import SwiftUI

struct ProfileView: View {
    @Environment(SessionStore.self) private var session
    @AppStorage(AppSettings.themeKey) private var theme: AppTheme = .system
    @State private var confirmLogout = false
    @State private var showDelete = false

    var body: some View {
        NavigationStack {
            List {
                if let user = session.user {
                    Section {
                        HStack(spacing: Spacing.m) {
                            AvatarView(name: user.name, size: 64, color: user.role.color)
                            VStack(alignment: .leading, spacing: Spacing.xs) {
                                Text(user.name).font(.title2.bold())
                                Text(user.email).font(.subheadline).foregroundStyle(.secondary)
                                RoleBadge(role: user.role)
                            }
                        }
                        .padding(.vertical, Spacing.xs)
                        .accessibilityElement(children: .combine)
                    }
                }

                Section("Account") {
                    NavigationLink { EditProfileView() } label: { Label("Edit Profile", systemImage: "person.text.rectangle") }
                    NavigationLink { QuizHistoryView() } label: { Label("Quiz History", systemImage: "chart.bar.xaxis") }
                    NavigationLink { FocusStatsView() } label: { Label("Study Time", systemImage: "timer") }
                    NavigationLink { AchievementsView() } label: { Label("Achievements", systemImage: "trophy") }
                }

                if session.role.canUseAdmin {
                    Section("Admin") {
                        NavigationLink { AdminView() } label: { Label("Admin", systemImage: "person.badge.key") }
                    }
                }

                Section("Preferences") {
                    Picker(selection: $theme) {
                        ForEach(AppTheme.allCases) { Text($0.title).tag($0) }
                    } label: {
                        Label("Appearance", systemImage: "circle.lefthalf.filled")
                    }
                    NavigationLink { FeedbackView() } label: { Label("Send Feedback", systemImage: "envelope") }
                }

                Section("Data") {
                    NavigationLink { ManageFilesView() } label: { Label("Manage Uploaded Files", systemImage: "folder") }
                    NavigationLink { ChatHistoryManagerView() } label: { Label("Manage AI Chat History", systemImage: "bubble.left.and.bubble.right") }
                }

                Section {
                    Button("Log Out", systemImage: "rectangle.portrait.and.arrow.right") { confirmLogout = true }
                    Button("Delete Account", systemImage: "trash", role: .destructive) { showDelete = true }
                        .foregroundStyle(Color.novaDanger)
                }
            }
            .navigationTitle("Profile")
            .confirmationDialog("Log out of Study Nova?", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("Log Out", role: .destructive) { session.signOut() }
            }
            .sheet(isPresented: $showDelete) { DeleteAccountView() }
        }
    }
}

/// The same list as the AI Chat tab, reachable from Settings for
/// renaming / deleting chats (design doc: "Manage AI Chat History").
struct ChatHistoryManagerView: View {
    @State private var vm = ChatListViewModel()
    @State private var confirmDeleteAll = false

    var body: some View {
        List {
            ForEach(vm.chats) { chat in
                VStack(alignment: .leading) {
                    Text(chat.title).font(.headline)
                    Text(chat.updatedAt.formatted(.relative(presentation: .named))).font(.caption).foregroundStyle(.secondary)
                }
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) { Task { await vm.delete(chat) } }
                }
            }
        }
        .overlay { if vm.chats.isEmpty { ContentUnavailableView("No chats", systemImage: "bubble.left.and.bubble.right") } }
        .navigationTitle("AI Chat History")
        .toolbar {
            if !vm.chats.isEmpty {
                Button("Delete All", role: .destructive) { confirmDeleteAll = true }
            }
        }
        .confirmationDialog("Delete all \(vm.chats.count) chats?", isPresented: $confirmDeleteAll, titleVisibility: .visible) {
            Button("Delete All Chats", role: .destructive) {
                Task { for chat in vm.chats { await vm.delete(chat) } }
            }
        } message: { Text("This can't be undone.") }
        .task { await vm.listen() }
        .errorAlert($vm.errorMessage)
    }
}
