//
//  AssignmentTests.swift
//  StudyNovaTests
//
//  Overdue and late rules, and the owner's progress overview.
//  Sprint 20 (group assignments)
//

import Testing
import Foundation
@testable import StudyNova

@MainActor
struct AssignmentTests {
    private let due = Date(timeIntervalSince1970: 1_800_000_000)
    private var assignment: GroupAssignment {
        GroupAssignment(title: "Lab 3", details: "", dueAt: due, createdBy: "tutor", createdAt: due)
    }
    private func member(_ id: String, role: UserRole = .student) -> GroupMember {
        var m = GroupMember(name: id, email: "\(id)@example.com", role: role, joinedAt: due)
        m.id = id
        return m
    }
    private func submission(_ id: String, at date: Date) -> AssignmentSubmission {
        var s = AssignmentSubmission(note: "", completedAt: date)
        s.id = id
        return s
    }

    @Test func overdueAfterTheDueDate() {
        #expect(!assignment.isOverdue(now: due.addingTimeInterval(-1)))
        #expect(assignment.isOverdue(now: due.addingTimeInterval(1)))
    }

    @Test func lateOnlyAfterTheDueDate() {
        #expect(!submission("a", at: due).isLate(for: assignment))
        #expect(submission("a", at: due.addingTimeInterval(60)).isLate(for: assignment))
    }

    @Test func progressIgnoresTheOwnerAndPeopleWhoLeft() {
        let progress = AssignmentProgress(members: [member("tutor", role: .faculty), member("a"), member("b")],
                                          submissions: [submission("a", at: due), submission("left", at: due)], ownerId: "tutor")
        #expect(progress.done.map(\.id) == ["a"])
        #expect(progress.waiting.map(\.id) == ["b"])
        #expect(progress.fraction == 0.5)
    }

    @Test func emptyGroupHasNoProgress() {
        let progress = AssignmentProgress(members: [member("tutor", role: .faculty)], submissions: [], ownerId: "tutor")
        #expect(progress.total == 0)
        #expect(progress.fraction == 0)
    }
}
