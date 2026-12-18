//
//  SignedInView.swift
//  StudyNova
//
//  A simple account screen: who is signed in, their role, and Log Out.
//  Sprint 4 shows it straight after logging in (proving the session works).
//  From Sprint 6 it is the "Account" tab, and Sprint 15 adds links to Quiz
//  History and Achievements. Sprint 16 replaces it with the full Profile.
//  Sprint 4 (sessions and routing)
//

import SwiftUI

struct SignedInView: View {
    @Environment(SessionStore.self) private var session
    @State private var confirmLogout = false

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
                    Section("Account") {
                        LabeledContent("Phone", value: user.phone)
                        LabeledContent("Day streak", value: "\(user.streak)")
                    }
                }
                Section {
                    Button("Log Out", systemImage: "rectangle.portrait.and.arrow.right") { confirmLogout = true }
                }
            }
            .navigationTitle("Account")
            .confirmationDialog("Log out of Study Nova?", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("Log Out", role: .destructive) { session.signOut() }
            }
        }
    }
}
