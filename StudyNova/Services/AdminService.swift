//
//  AdminService.swift
//  StudyNova
//
//  Admin actions: totals, feedback, and turning accounts off or on.
//  Everything goes through Cloud Functions that check the admin role, so
//  the app never gets anyone's files, chats, results or contact details.
//

import Foundation

struct AdminOverview: Codable, Equatable {
    var students: Int
    var faculty: Int
    var turnedOff: Int
    var groups: Int
    var feedback: Int
}

struct AdminUser: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var role: UserRole
    var disabled: Bool
}

struct AdminFeedback: Codable, Identifiable, Hashable {
    var id: String
    var rating: Int
    var category: String
    var message: String
    /// Milliseconds since 1970, set by the server.
    var sentAt: Double

    var date: Date { Date(timeIntervalSince1970: sentAt / 1000) }
}

struct AdminService {
    func overview() async throws -> AdminOverview {
        try await CloudFunctions.call("adminOverview", Empty(), as: AdminOverview.self)
    }

    func users() async throws -> [AdminUser] {
        struct Res: Codable { let users: [AdminUser] }
        return try await CloudFunctions.call("adminListUsers", Empty(), as: Res.self).users
    }

    func feedback() async throws -> [AdminFeedback] {
        struct Res: Codable { let feedback: [AdminFeedback] }
        return try await CloudFunctions.call("adminListFeedback", Empty(), as: Res.self).feedback
    }

    func setAccount(_ userId: String, disabled: Bool) async throws {
        struct Req: Codable { let userId: String; let disabled: Bool }
        _ = try await CloudFunctions.call("adminSetAccount", Req(userId: userId, disabled: disabled), as: OKResponse.self)
    }
}
