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

}
