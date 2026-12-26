//
//  AssignmentModels.swift
//  StudyNova
//
//  Group assignments and who has finished them.
//  Firestore layout:
//    groups/{groupId}/assignments/{id}                    - set by the group owner
//    groups/{groupId}/assignments/{id}/submissions/{uid}  - one per student who is done
//  Sprint 20 (group assignments)
//

import Foundation
import FirebaseFirestore

struct GroupAssignment: Codable, Identifiable, Hashable {
    @DocumentID var id: String?
    var title: String
    var details: String
    var dueAt: Date
    var createdBy: String
    var createdAt: Date

    func isOverdue(now: Date = Date()) -> Bool { dueAt < now }
}

struct AssignmentSubmission: Codable, Identifiable, Hashable {
    @DocumentID var id: String?     // = user id
    var note: String
    /// Set by the server's clock; nil for a moment while it is being saved.
    var completedAt: Date?

    func isLate(for assignment: GroupAssignment) -> Bool {
        (completedAt ?? Date()) > assignment.dueAt
    }
}

/// The owner's overview of one assignment, kept separate for unit tests.
struct AssignmentProgress {
    struct Entry: Identifiable {
        let member: GroupMember
        let submission: AssignmentSubmission?
        var id: String { member.id ?? member.email }
    }
    let done: [Entry]
    let waiting: [Entry]
    var total: Int { done.count + waiting.count }
    var fraction: Double { total == 0 ? 0 : Double(done.count) / Double(total) }

    /// Matches submissions to current members, leaving out the owner and
    /// anyone who has left the group.
    init(members: [GroupMember], submissions: [AssignmentSubmission], ownerId: String) {
        let byId = Dictionary(submissions.compactMap { s in s.id.map { ($0, s) } }, uniquingKeysWith: { first, _ in first })
        let entries = members.filter { $0.id != ownerId }
            .map { member in Entry(member: member, submission: member.id.flatMap { byId[$0] }) }
        done = entries.filter { $0.submission != nil }
        waiting = entries.filter { $0.submission == nil }
    }
}
