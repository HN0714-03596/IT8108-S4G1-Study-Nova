//
//  CloudFunctions.swift
//  StudyNova
//
//  Thin typed wrapper around Firebase callable Cloud Functions.
//  Anything secret (the Claude API key, verification-code checks, role
//  assignment, quiz answers) happens on the server in functions/src,
//  never inside the app.
//  Sprint 5 (backend structure)
//

import Foundation
import FirebaseFunctions

enum CloudFunctions {
    private static let functions = Functions.functions(region: AppConfig.functionsRegion)

    /// Calls a function with an Encodable request and decodes the reply.
    static func call<Request: Encodable, Response: Decodable>(
        _ name: String, _ request: Request, as: Response.Type = Response.self,
        timeout: TimeInterval = 70
    ) async throws -> Response {
        let callable = functions.httpsCallable(name)
        callable.timeoutInterval = timeout
        do {
            // Encode with JSONEncoder -> plain dictionary for the callable,
            // then decode the plain reply back with JSONDecoder.
            let payload = try JSONSerialization.jsonObject(with: JSONEncoder().encode(request))
            let result = try await callable.call(payload)
            let replyData = try JSONSerialization.data(withJSONObject: result.data ?? [:], options: [.fragmentsAllowed])
            return try JSONDecoder().decode(Response.self, from: replyData)
        } catch {
            throw AppError.from(error)
        }
    }
}

struct Empty: Codable {}
struct OKResponse: Codable { var ok: Bool }
struct TokenResponse: Codable { var token: String }

/// One error type for the whole app, with messages written for users.
enum AppError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self { case .message(let text): text }
    }

    /// Turns Firebase / network errors into friendly text. Cloud Functions
    /// send our own messages (e.g. "Email not found") in the error details.
    static func from(_ error: Error) -> AppError {
        if let app = error as? AppError { return app }
        let ns = error as NSError
        if ns.domain == FunctionsErrorDomain {
            return .message(ns.localizedDescription)
        }
        if ns.domain == NSURLErrorDomain {
            return .message("You appear to be offline. Check your connection and try again.")
        }
        return .message(error.localizedDescription)
    }
}
