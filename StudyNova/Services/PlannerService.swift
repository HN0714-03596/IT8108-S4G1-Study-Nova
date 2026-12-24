//
//  PlannerService.swift
//  StudyNova
//
//  Reads and writes the user's planner events in Firestore.
//  Sprint 17 (study planner)
//

import Foundation
import FirebaseFirestore

extension FS {
    static func events(_ uid: String) -> CollectionReference { user(uid).collection("events") }
}

struct PlannerService {
    func eventsStream() throws -> AsyncThrowingStream<[StudyEvent], Error> {
        FS.listen(FS.events(try FS.uid).order(by: "startsAt"))
    }

    /// Adds a new event, or replaces the existing one with the same id.
    func save(_ event: StudyEvent, id: String? = nil) throws {
        let events = FS.events(try FS.uid)
        let document = (id ?? event.id).map { events.document($0) } ?? events.document()
        try document.setData(from: event)
    }

    func setDone(_ done: Bool, for event: StudyEvent) async throws {
        guard let id = event.id else { return }
        try await FS.events(try FS.uid).document(id).updateData(["isDone": done])
    }

    func delete(_ event: StudyEvent) async throws {
        guard let id = event.id else { return }
        try await FS.events(try FS.uid).document(id).delete()
    }
}
