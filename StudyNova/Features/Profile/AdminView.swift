//
//  AdminView.swift
//  StudyNova
//
//  Admin screens, opened from Profile: totals, the feedback users sent
//  (without names) and the accounts list, where an account can be turned
//  off or on. Private files, chats and results are never shown.
//

import SwiftUI

struct AdminView: View {
    @State private var overview: AdminOverview?
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section("Totals") {
                if let overview {
                    LabeledContent("Students", value: "\(overview.students)")
                    LabeledContent("Faculty", value: "\(overview.faculty)")
                    LabeledContent("Groups", value: "\(overview.groups)")
                    LabeledContent("Feedback received", value: "\(overview.feedback)")
                    LabeledContent("Accounts turned off", value: "\(overview.turnedOff)")
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            Section {
                NavigationLink { AdminUsersView() } label: { Label("Accounts", systemImage: "person.2") }
                NavigationLink { AdminFeedbackView() } label: { Label("Feedback", systemImage: "envelope.open") }
            } footer: {
                Text("Users' files, chats, quiz results, emails and phone numbers are private and are not shown to the admin.")
            }
        }
        .navigationTitle("Admin")
        .task { await load() }
        .refreshable { await load() }
        .errorAlert($errorMessage)
    }

    private func load() async {
        do { overview = try await AdminService().overview() }
        catch { errorMessage = error.localizedDescription }
    }
}

struct AdminUsersView: View {
    @State private var users: [AdminUser] = []
    @State private var search = ""
    @State private var isLoading = true
    @State private var selected: AdminUser?
    @State private var errorMessage: String?

    private var filtered: [AdminUser] {
        search.isEmpty ? users : users.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        List(filtered) { user in
            HStack(spacing: Spacing.m) {
                AvatarView(name: user.name, size: 40, color: user.disabled ? .gray : user.role.color)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(user.name).font(.headline)
                    HStack(spacing: Spacing.xs) {
                        RoleBadge(role: user.role)
                        if user.disabled { Text("Turned off").font(.caption).foregroundStyle(Color.novaDanger) }
                    }
                }
                Spacer()
                if user.role != .admin {
                    Button(user.disabled ? "Turn On" : "Turn Off") { selected = user }
                        .buttonStyle(.bordered)
                        .tint(user.disabled ? Color.novaPrimary : Color.novaDanger)
                        .accessibilityLabel("\(user.disabled ? "Turn on" : "Turn off") \(user.name)'s account")
                }
            }
        }
        .overlay {
            if isLoading { ProgressView() }
            else if filtered.isEmpty { ContentUnavailableView("No accounts found", systemImage: "person.2") }
        }
        .searchable(text: $search, prompt: "Search accounts")
        .navigationTitle("Accounts")
        .task { await load() }
        .refreshable { await load() }
        .alert(selected.map { "\($0.disabled ? "Turn on" : "Turn off") \($0.name)'s account?" } ?? "",
               isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }),
               presenting: selected) { user in
            Button(user.disabled ? "Turn On" : "Turn Off", role: user.disabled ? nil : .destructive) {
                Task { await toggle(user) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { user in
            Text(user.disabled ? "They will be able to log in again."
                               : "They will be logged out and can't log in until it is turned on again. Nothing is deleted.")
        }
        .errorAlert($errorMessage)
    }

    private func load() async {
        do { users = try await AdminService().users() }
        catch { errorMessage = error.localizedDescription }
        isLoading = false
    }

    private func toggle(_ user: AdminUser) async {
        do {
            try await AdminService().setAccount(user.id, disabled: !user.disabled)
            await load()
        } catch { errorMessage = error.localizedDescription }
    }
}

struct AdminFeedbackView: View {
    @State private var items: [AdminFeedback] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        List(items) { item in
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack {
                    Text(item.category).font(.headline)
                    Spacer()
                    Label("\(item.rating) of 5", systemImage: "star.fill")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Text(item.message.isEmpty ? "No message" : item.message)
                    .foregroundStyle(item.message.isEmpty ? .secondary : .primary)
                Text(item.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(.vertical, Spacing.xs)
        }
        .overlay {
            if isLoading { ProgressView() }
            else if items.isEmpty { ContentUnavailableView("No feedback yet", systemImage: "envelope.open") }
        }
        .navigationTitle("Feedback")
        .task { await load() }
        .refreshable { await load() }
        .errorAlert($errorMessage)
    }

    private func load() async {
        do { items = try await AdminService().feedback() }
        catch { errorMessage = error.localizedDescription }
        isLoading = false
    }
}
