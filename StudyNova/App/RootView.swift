//
//  RootView.swift
//  StudyNova
//
//  Decides what the user sees: the boot animation first, then either
//  the welcome/auth flow, the guest quiz flow, or the main app.
//  Sprint 2 (boot animation) + Sprint 4 (session routing)
//

import SwiftUI

struct RootView: View {
    @Environment(SessionStore.self) private var session
    @State private var bootFinished = false

    var body: some View {
        ZStack {
            if !bootFinished {
                BootAnimationView { bootFinished = true }
                    .transition(.opacity)
            } else {
                content
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: bootFinished)
        .animation(.easeInOut(duration: 0.3), value: session.state)
        .task { session.start() }
        .alert("Logged Out", isPresented: Binding(get: { session.notice != nil }, set: { if !$0 { session.notice = nil } })) {
            Button("OK") {}
        } message: {
            Text(session.notice ?? "")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch session.state {
        case .loading:
            ProgressView("Loading…")
        case .signedOut:
            WelcomeView()
        case .guest:
            GuestHomeView()
        case .signedIn:
            MainTabView()
        }
    }
}
