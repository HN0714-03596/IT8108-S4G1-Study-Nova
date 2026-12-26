//
//  AssignmentService.swift
//  StudyNova
//
//  Assignments inside a group. The security rules only let the group owner
//  create, edit and delete them, and only let students mark their own work.
//  Sprint 20 (group assignments)
//

import Foundation
import FirebaseFirestore

extension FS {
    static func assignments(_ groupId: String) -> CollectionReference { groups.document(groupId).collection("assignments") }
    static func submissions(_ groupId: String, _ assignmentId: String) -> CollectionReference {
        assignments(groupId).document(assignmentId).collection("submissions")
    }
}

struct AssignmentService {
    let groupId: String

    func assignmentsStream() -> AsyncThrowingStream<[GroupAssignment], Error> {
        FS.listen(FS.assignments(groupId).order(by: "dueAt"))
    }

    func assignmentStream(_ id: String) -> AsyncThrowingStream<GroupAssignment?, Error> {
        FS.listen(FS.assignments(groupId).document(id))
    }

    // MARK: Group owner

    func save(id: String?, title: String, details: String, dueAt: Date) async throws {
        if let id {
            try await FS.assignments(groupId).document(id).updateData(["title": title, "details": details, "dueAt": Timestamp(date: dueAt)])
        } else {
            let owner = try FS.uid
            try await FS.assignments(groupId).document().setData([
                "title": title, "details": details, "dueAt": Timestamp(date: dueAt),
                "createdBy": owner, "createdAt": Timestamp(date: Date()),
            ])
        }
    }

    /// Firestore doesn't delete subcollections by itself, so the
    /// submissions are removed together with the assignment.
    func delete(_ id: String) async throws {
        let submissions = try await FS.submissions(groupId, id).getDocuments()
        let batch = FS.db.batch()
        submissions.documents.forEach { batch.deleteDocument($0.reference) }
        batch.deleteDocument(FS.assignments(groupId).document(id))
        try await batch.commit()
    }

    func submissionsStream(_ assignmentId: String) -> AsyncThrowingStream<[AssignmentSubmission], Error> {
        FS.listen(FS.submissions(groupId, assignmentId))
    }

    // MARK: Students

    func mySubmissionStream(_ assignmentId: String) throws -> AsyncThrowingStream<AssignmentSubmission?, Error> {
        FS.listen(FS.submissions(groupId, assignmentId).document(try FS.uid))
    }

    func markDone(_ assignmentId: String, note: String) async throws {
        try await FS.submissions(groupId, assignmentId).document(try FS.uid)
            .setData(["note": note, "completedAt": FieldValue.serverTimestamp()])
    }

    func undo(_ assignmentId: String) async throws {
        try await FS.submissions(groupId, assignmentId).document(try FS.uid).delete()
    }
}
