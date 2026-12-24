//
//  FocusService.swift
//  StudyNova
//
//  Saves finished focus sessions and streams the last 30 days.
//  Sprint 18 (focus timer)
//

import Foundation
import FirebaseFirestore

extension FS {
    static func focusSessions(_ uid: String) -> CollectionReference { user(uid).collection("focusSessions") }
}

struct FocusService {
    func save(_ session: FocusSession) throws {
        let document = FS.focusSessions(try FS.uid).document()
        try document.setData(from: session)
    }

    func recentStream() throws -> AsyncThrowingStream<[FocusSession], Error> {
        let today = Calendar.current.startOfDay(for: Date())
        let start = Calendar.current.date(byAdding: .day, value: -29, to: today) ?? today
        return FS.listen(FS.focusSessions(try FS.uid)
            .whereField("endedAt", isGreaterThanOrEqualTo: start)
            .order(by: "endedAt", descending: true))
    }
}
