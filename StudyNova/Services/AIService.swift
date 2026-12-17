//
//  AIService.swift
//  StudyNova
//
//  Talks to the AI Cloud Functions, which call Claude with the
//  user's files. The app never holds the Claude API key.
//    - generateStudyMaterial: summary / flashcards / quiz from files
//    - chatWithAssistant: AI study assistant reply grounded in materials
//  Sprint 8 (AI generation), Sprint 10 (AI chat)
//

import Foundation

struct GenerateRequest: Codable {
    var materialIds: [String]
    var type: GeneratedType
    var difficulty: Difficulty
    var count: Int          // flashcards or questions
    var title: String?
}

<<<<<<< HEAD


struct GenerateResponse: Codable { var id: String }

struct ChatRequest: Codable {
    var chatId: String?
    var message: String
    var materialIds: [String]
}

struct ChatResponse: Codable {
    var chatId: String
    var reply: String
    var title: String
}

<<<<<<< HEAD
=======
=======
struct GenerateResponse: Codable { var id: String }

>>>>>>> origin/main

struct AIService {
    /// Returns the id of the new users/{uid}/generated document.
    func generate(_ request: GenerateRequest) async throws -> String {
        try await CloudFunctions.call("generateStudyMaterial", request, as: GenerateResponse.self, timeout: 300).id
    }
<<<<<<< HEAD

=======
<<<<<<< HEAD
>>>>>>> origin/main
    func chat(_ request: ChatRequest) async throws -> ChatResponse {
        try await CloudFunctions.call("chatWithAssistant", request, as: ChatResponse.self, timeout: 120)
    }
}


=======
}
>>>>>>> origin/main
