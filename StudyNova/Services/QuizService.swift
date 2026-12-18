//
//  QuizService.swift
//  StudyNova
//
//  Individual quiz results (history) and the live, Kahoot-style group
//  quiz. Scoring for live quizzes runs on the server so players can't
//  change their own score or read the answers.
//  Sprint 13 (quizzes), Sprint 14 (live quiz), Sprint 15 (history)
//

import Foundation
import FirebaseFirestore

struct QuizService {
    // MARK: Individual

    func saveAttempt(_ attempt: QuizAttempt) async throws {
        _ = try FS.attempts(try FS.uid).addDocument(from: attempt)
        // Trophies (first quiz, perfect score...) are awarded by the
        // onAttemptCreated Cloud Function.
    }

    func attemptsStream(quizId: String? = nil) throws -> AsyncThrowingStream<[QuizAttempt], Error> {
        var query: Query = FS.attempts(try FS.uid)
        if let quizId { query = query.whereField("quizId", isEqualTo: quizId) }
        return FS.listen(query.order(by: "createdAt", descending: true))
    }

    // MARK: Live group quiz (Sprint 14)

    struct HostRequest: Codable {
        var quizId: String
        var questionCount: Int
        var secondsPerQuestion: Int
        var groupId: String?
    }
    struct HostResponse: Codable { var sessionId: String; var code: String }
    struct JoinResponse: Codable { var sessionId: String }

    func hostLiveQuiz(_ request: HostRequest) async throws -> HostResponse {
        try await CloudFunctions.call("hostLiveQuiz", request, as: HostResponse.self)
    }

    func joinLiveQuiz(code: String, displayName: String) async throws -> String {
        struct Req: Codable { let code: String; let displayName: String }
        return try await CloudFunctions.call("joinLiveQuiz", Req(code: code, displayName: displayName), as: JoinResponse.self).sessionId
    }

    /// Host controls: "start" (lobby -> first question), "reveal", "next", "end".
    func control(sessionId: String, action: String) async throws {
        struct Req: Codable { let sessionId: String; let action: String }
        _ = try await CloudFunctions.call("controlLiveQuiz", Req(sessionId: sessionId, action: action), as: OKResponse.self)
    }

    func submitAnswer(sessionId: String, questionIndex: Int, answerIndex: Int) async throws {
        struct Req: Codable { let sessionId: String; let questionIndex: Int; let answerIndex: Int }
        _ = try await CloudFunctions.call("submitLiveAnswer", Req(sessionId: sessionId, questionIndex: questionIndex, answerIndex: answerIndex), as: OKResponse.self)
    }

    func sessionStream(_ id: String) -> AsyncThrowingStream<LiveSession?, Error> {
        FS.listen(FS.liveSessions.document(id))
    }

    func playersStream(_ id: String) -> AsyncThrowingStream<[LivePlayer], Error> {
        FS.listen(FS.liveSessions.document(id).collection("players").order(by: "score", descending: true))
    }
}
