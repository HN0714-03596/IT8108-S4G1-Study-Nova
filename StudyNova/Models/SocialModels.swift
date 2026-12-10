//
//  SocialModels.swift
//  StudyNova
//
//  Groups, members, chat, quizzes, live sessions and trophies.
//  Firestore layout:
//    groups/{groupId}                       - name, 6-digit code, owner
//    groups/{groupId}/members/{uid}         - membership + role
//    groups/{groupId}/materials/{id}        - faculty-shared files, by week
//    users/{uid}/chats/{chatId}/messages/{} - AI chat history
//    users/{uid}/attempts/{id}              - quiz history
//    liveSessions/{sessionId}/players/{uid} - live group quiz
//

import SwiftUI
import FirebaseFirestore

// MARK: - Groups

struct StudyGroup: Codable, Identifiable, Hashable {
    @DocumentID var id: String?
    var name: String
    var courseCode: String
    var details: String
    var code: String            // 6 digits, unique
    var ownerId: String
    var ownerName: String
    var memberCount: Int
    var memberIds: [String]
    var createdAt: Date

    /// Deep link encoded in the group's QR code.
    var joinURL: URL { URL(string: "studynova://join?code=\(code)")! }
}

struct GroupMember: Codable, Identifiable, Hashable {
    @DocumentID var id: String?     // = user id
    var name: String
    var email: String
    var role: UserRole
    var joinedAt: Date
    var quizzesTaken: Int = 0
    var averageScore: Double = 0
}

struct GroupMaterial: Codable, Identifiable, Hashable {
    @DocumentID var id: String?
    var name: String
    var kind: FileKind
    var week: Int
    var storagePath: String
    var sizeBytes: Int
    var uploadedBy: String
    var createdAt: Date
    var generatedId: String?        // when a faculty shares a generated quiz/summary
}

// MARK: - AI chat

struct ChatThread: Codable, Identifiable, Hashable {
    @DocumentID var id: String?
    var title: String
    var updatedAt: Date
    var lastMessage: String
    var materialIds: [String] = []
}

struct ChatMessage: Codable, Identifiable, Hashable {
    @DocumentID var id: String?
    var role: Role
    var text: String
    var createdAt: Date
    enum Role: String, Codable { case user, assistant }
}

// MARK: - Quizzes

enum QuizMode: String, Codable, CaseIterable, Identifiable {
    case individual, group
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct QuizAttempt: Codable, Identifiable, Hashable {
    @DocumentID var id: String?
    var quizId: String
    var quizTitle: String
    var mode: QuizMode
    var correct: Int
    var total: Int
    var durationSeconds: Int
    var rank: Int?
    var players: Int?
    var createdAt: Date
    var score: Double { total == 0 ? 0 : Double(correct) / Double(total) }
}

// MARK: - Live (Kahoot-style) quiz

enum LiveStatus: String, Codable { case lobby, question, reveal, finished }

struct LiveSession: Codable, Identifiable, Hashable {
    @DocumentID var id: String?
    var code: String
    var hostId: String
    var hostName: String
    var quizId: String
    var quizTitle: String
    var sourceNames: [String]
    var groupId: String?
    var secondsPerQuestion: Int
    /// Questions as players see them: the server sets correctIndex to -1
    /// here and keeps the real answers in a private document.
    var questions: [QuizQuestion]
    var status: LiveStatus
    var currentIndex: Int
    /// Filled in by the server only when the current question is revealed.
    var revealedCorrectIndex: Int?
    var questionStartedAt: Date?
    var createdAt: Date
}

struct LivePlayer: Codable, Identifiable, Hashable {
    @DocumentID var id: String?
    var name: String
    var isGuest: Bool
    var score: Int
    var correct: Int
    var lastAnswerIndex: Int?
    var lastAnsweredQuestion: Int?
    var joinedAt: Date
}

// MARK: - Trophies

struct Trophy: Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
    let icon: String
    let color: Color

    static let all: [Trophy] = [
        Trophy(id: "first_quiz", title: "First Quiz", detail: "Finish your first quiz", icon: "flag.checkered", color: .blue),
        Trophy(id: "perfect", title: "Perfect Score", detail: "Get 100% on a quiz", icon: "star.fill", color: .yellow),
        Trophy(id: "streak7", title: "7-Day Streak", detail: "Study 7 days in a row", icon: "flame.fill", color: .orange),
        Trophy(id: "top3", title: "Podium", detail: "Finish top 3 in a live quiz", icon: "trophy.fill", color: .purple),
        Trophy(id: "creator", title: "Creator", detail: "Generate 5 study materials", icon: "wand.and.stars", color: .teal),
        Trophy(id: "social", title: "Team Player", detail: "Join a study group", icon: "person.3.fill", color: .green),
    ]
}
