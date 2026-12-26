//
//  SessionStore.swift
//  StudyNova
//
//  Single source of truth for "who is using the app". Listens to Firebase
//  Auth, loads the user's profile document and exposes a simple state the
//  RootView switches on. Also updates the daily login streak.
//  Sprint 4 (sessions and routing)
//

import Foundation
import Observation
import FirebaseAuth
import FirebaseFirestore

@MainActor
@Observable
final class SessionStore {
    enum State: Equatable { case loading, signedOut, guest, signedIn }

    private(set) var state: State = .loading
    private(set) var user: AppUser?
    /// Name a guest typed before joining a live quiz.
    var guestName: String = ""
    /// Live-quiz code a guest scanned / typed before signing in anonymously.
    var pendingJoinCode: String?
    /// Why the user was logged out, shown once by RootView.
    var notice: String?

    var uid: String? { Auth.auth().currentUser?.uid }
    var role: UserRole { state == .guest ? .guest : (user?.role ?? .student) }

    private var authHandle: AuthStateDidChangeListenerHandle?
    private var profileListener: ListenerRegistration?
    private let db = Firestore.firestore()

    func start() {
        guard authHandle == nil else { return }
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, firebaseUser in
            Task { @MainActor in self?.handle(firebaseUser) }
        }
    }

    private func handle(_ firebaseUser: FirebaseAuth.User?) {
        profileListener?.remove()
        profileListener = nil

        guard let firebaseUser else {
            user = nil
            state = .signedOut
            // The next user of this device shouldn't get these reminders.
            ReminderService.cancelAll()
            FocusTimer.shared.reset()
            return
        }
        if firebaseUser.isAnonymous {
            user = nil
            state = .guest
            return
        }
        // Keep the profile live so edits made on another device appear here.
        profileListener = db.collection("users").document(firebaseUser.uid)
            .addSnapshotListener { [weak self] snapshot, _ in
                Task { @MainActor in
                    guard let self else { return }
                    if let snapshot, snapshot.exists, let profile = try? snapshot.data(as: AppUser.self) {
                        if profile.disabled == true {
                            self.notice = AuthService.turnedOffMessage
                            self.signOut()
                            return
                        }
                        self.user = profile
                        self.state = .signedIn
                        await self.updateStreakIfNeeded(profile)
                    } else if self.state == .loading {
                        // Cold launch with an account that never finished
                        // registering: sign out so the user can start again.
                        self.signOut()
                    }
                    // Otherwise (state == .signedOut) the registration flow is
                    // still on screen and completeRegistration is creating the
                    // profile; the listener fires again once it exists.
                }
            }
    }

    /// Counts consecutive days the user opened the app (Trophies feature).
    private func updateStreakIfNeeded(_ profile: AppUser) async {
        guard let id = profile.id else { return }
        let today = Self.dayString(Date())
        guard profile.lastActiveDay != today else { return }
        let yesterday = Self.dayString(Calendar.current.date(byAdding: .day, value: -1, to: Date())!)
        let newStreak = profile.lastActiveDay == yesterday ? profile.streak + 1 : 1
        try? await db.collection("users").document(id).updateData([
            "streak": newStreak,
            "lastActiveDay": today,
        ])
    }

    static func dayString(_ date: Date) -> String {
        date.formatted(.iso8601.year().month().day())
    }

    func signOut() {
        try? Auth.auth().signOut()
        guestName = ""
        pendingJoinCode = nil
    }
}
