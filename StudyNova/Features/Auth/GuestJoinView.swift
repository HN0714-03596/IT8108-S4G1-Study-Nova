//
//  GuestJoinView.swift
//  StudyNova
//
//  Guest role (design doc: "Guest can join a group quiz using the QR code,
//  they are not required to have an account"). The guest types a display
//  name and the room code (or scans the QR); the app signs in anonymously
//  and joins. Guests only see the live quiz, with an option to create an
//  account afterwards.
//  Sprint 12 (guest access)
//

import SwiftUI

struct GuestJoinView: View {
    @Environment(SessionStore.self) private var session
    @State private var name = ""
    @State private var code = ""
    @State private var isJoining = false
    @State private var showScanner = false
    @State private var errorMessage: String?

    private var canJoin: Bool { Validators.isValidName(name) && Validators.isSixDigitCode(code) && !isJoining }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                Text("Join as Guest").font(.largeTitle.bold())
                Text("No account needed. Enter a name your classmates will see and the quiz code on the host's screen.")
                    .foregroundStyle(.secondary)
                NovaTextField(label: "Display name", text: $name, prompt: "e.g. Sara", contentType: .nickname)
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text("Quiz code").font(.subheadline).foregroundStyle(.secondary)
                    CodeEntryField(code: $code, autoFocus: false).frame(maxWidth: .infinity)
                }
                SecondaryButton(title: "Scan QR Code", systemImage: "qrcode.viewfinder") { showScanner = true }
                PrimaryButton(title: "Join Quiz", isLoading: isJoining) { Task { await join() } }
                    .disabled(!canJoin)
                Label("Guests can take part in live quizzes only. Results aren't saved to a history.",
                      systemImage: "info.circle")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(Spacing.l)
            .readableWidth()
        }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showScanner) {
            QRScannerSheet(title: "Scan Quiz QR Code") { scanned in
                showScanner = false
                code = scanned
            }
        }
        .errorAlert($errorMessage)
    }

    private func join() async {
        isJoining = true
        defer { isJoining = false }
        do {
            session.guestName = name.trimmed
            session.pendingJoinCode = code
            try await AuthService().signInAsGuest()
            // RootView switches to GuestHomeView, which finishes the join.
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// What a guest sees after signing in anonymously: the live quiz only.
struct GuestHomeView: View {
    @Environment(SessionStore.self) private var session
    @State private var liveSessionId: String?
    @State private var code = ""
    @State private var errorMessage: String?
    @State private var isJoining = false

    var body: some View {
        NavigationStack {
            Group {
                if let liveSessionId {
                    LiveQuizContainer(sessionId: liveSessionId)
                } else {
                    VStack(spacing: Spacing.l) {
                        Text("Hi \(session.guestName.isEmpty ? "Guest" : session.guestName)!").font(.largeTitle.bold())
                        Text("Enter a quiz code to join.").foregroundStyle(.secondary)
                        CodeEntryField(code: $code)
                        PrimaryButton(title: "Join", isLoading: isJoining) { Task { await join(code) } }
                            .disabled(!Validators.isSixDigitCode(code))
                    }
                    .padding(Spacing.l)
                    .readableWidth()
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Leave") { session.signOut() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Create Account") { session.signOut() }
                }
            }
        }
        .task {
            if let pending = session.pendingJoinCode {
                session.pendingJoinCode = nil
                await join(pending)
            }
        }
        .errorAlert($errorMessage)
    }

    private func join(_ code: String) async {
        isJoining = true
        defer { isJoining = false }
        do {
            liveSessionId = try await QuizService().joinLiveQuiz(code: code, displayName: session.guestName.isEmpty ? "Guest" : session.guestName)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
