//
//  AppUser.swift
//  StudyNova
//
//  The signed-in user's profile document (users/{uid}) and the roles
//  from the design document (Faculty, Student and Guest) plus Admin.
//  Sprint 3 (registration + roles)
//

import SwiftUI
import FirebaseFirestore

enum UserRole: String, Codable, CaseIterable {
    case faculty, student, guest, admin

    var title: String {
        switch self {
        case .faculty: "Faculty"
        case .student: "Student"
        case .guest: "Guest"
        case .admin: "Admin"
        }
    }

    var color: Color {
        switch self {
        case .faculty: .novaAccent
        case .student: .novaPrimary
        case .guest: .secondary
        case .admin: .novaDanger
        }
    }

    /// Faculty are recognised by their registration email, as stated in the
    /// design document ("faculty members, who are identified through their
    /// registration email"). The domains live in AppConfig so the group can
    /// change them in one place. The server re-checks this in a Cloud
    /// Function so a user can't make themselves faculty.
    static func from(email: String) -> UserRole {
        let domain = email.lowercased().split(separator: "@").last.map(String.init) ?? ""
        return AppConfig.facultyDomains.contains(domain) ? .faculty : .student
    }

    // Permissions used to show / hide features in the UI.
    var canCreateGroups: Bool { self == .faculty }
    var canUploadToGroups: Bool { self == .faculty }
    var canManageMembers: Bool { self == .faculty }
    var canUseAIChat: Bool { self != .guest }
    var canUploadMaterials: Bool { self != .guest }
    /// The server checks this too. The role is only set in the Firebase console.
    var canUseAdmin: Bool { self == .admin }
}

struct AppUser: Codable, Identifiable, Hashable {
    @DocumentID var id: String?
    var name: String
    var email: String
    var phone: String
    var role: UserRole
    var createdAt: Date
    var streak: Int = 0
    var lastActiveDay: String? = nil
    var trophyIDs: [String] = []
    /// True when the admin turned the account off.
    var disabled: Bool? = nil

    var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }
}

enum AppConfig {
    /// Email domains that count as faculty. Students use @student.polytechnic.bh.
    static let facultyDomains: Set<String> = ["polytechnic.bh"]
    /// Cloud Functions region; must match functions/src/index.ts.
    static let functionsRegion = "europe-west1"
    static let maxUploadBytes = 25 * 1024 * 1024
}
