//
//  StudyModels.swift
//  StudyNova
//
//  Uploaded files and AI-generated study material.
//  Firestore layout:
//    users/{uid}/materials/{id}   - uploaded files (file itself in Storage)
//    users/{uid}/generated/{id}   - summaries, flashcard sets, quizzes
//  Sprint 5 (backend structure), used from Sprint 7 onwards
//

import SwiftUI
import FirebaseFirestore

enum FileKind: String, Codable {
    case pdf, slides, document, image, text, other

    static func from(fileExtension ext: String) -> FileKind {
        switch ext.lowercased() {
        case "pdf": .pdf
        case "ppt", "pptx", "key": .slides
        case "doc", "docx", "pages", "rtf": .document
        case "png", "jpg", "jpeg", "heic": .image
        case "txt", "md": .text
        default: .other
        }
    }

    var icon: String {
        switch self {
        case .pdf: "doc.richtext.fill"
        case .slides: "rectangle.on.rectangle.angled.fill"
        case .document: "doc.text.fill"
        case .image: "photo.fill"
        case .text: "text.alignleft"
        case .other: "doc.fill"
        }
    }

    var color: Color {
        switch self {
        case .pdf: .typePDF
        case .slides: .typeSlides
        case .document: .novaPrimary
        case .image: .novaSuccess
        default: .secondary
        }
    }
}

struct StudyMaterial: Codable, Identifiable, Hashable {
    @DocumentID var id: String?
    var ownerId: String
    var name: String
    var kind: FileKind
    var sizeBytes: Int
    var storagePath: String
    var contentType: String
    var course: String?
    var createdAt: Date

    var sizeText: String { ByteCountFormatter.string(fromByteCount: Int64(sizeBytes), countStyle: .file) }
}

enum GeneratedType: String, Codable, CaseIterable, Identifiable {
    case summary, flashcards, quiz
    var id: String { rawValue }
    var title: String {
        switch self {
        case .summary: "Summary"
        case .flashcards: "Flashcards"
        case .quiz: "Quiz"
        }
    }
    var icon: String {
        switch self {
        case .summary: "text.book.closed.fill"
        case .flashcards: "rectangle.stack.fill"
        case .quiz: "checklist"
        }
    }
    var color: Color {
        switch self {
        case .summary: .typeSummary
        case .flashcards: .typeFlashcards
        case .quiz: .typeQuiz
        }
    }
}

enum Difficulty: String, Codable, CaseIterable, Identifiable {
    case easy, medium, hard
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct SummarySection: Codable, Hashable {
    var heading: String
    var body: String
}

struct Flashcard: Codable, Hashable, Identifiable {
    var id: String
    var front: String
    var back: String
}

struct QuizQuestion: Codable, Hashable, Identifiable {
    var id: String
    var prompt: String
    var options: [String]       // always 4
    var correctIndex: Int
    var explanation: String
}

struct GeneratedMaterial: Codable, Identifiable, Hashable {
    @DocumentID var id: String?
    var ownerId: String
    var title: String
    var type: GeneratedType
    var sourceMaterialIds: [String]
    var sourceNames: [String]
    var difficulty: Difficulty
    var createdAt: Date
    // Only the field that matches `type` is filled in.
    var summary: [SummarySection]?
    var flashcards: [Flashcard]?
    var questions: [QuizQuestion]?
    /// Flashcard ids the user marked as "known".
    var knownCardIds: [String]?
}
