//
//  FocusModels.swift
//  StudyNova
//
//  Finished focus sessions and the statistics made from them.
//  Firestore layout: users/{uid}/focusSessions/{id}
//  Sprint 18 (focus timer)
//

import Foundation
import FirebaseFirestore

struct FocusSession: Codable, Identifiable, Hashable {
    @DocumentID var id: String?
    var minutes: Int
    var course: String
    var endedAt: Date
}

/// Totals for the charts, kept separate so they can be unit-tested.
enum FocusStats {
    struct DayTotal: Identifiable, Equatable {
        let day: Date
        let minutes: Int
        var id: Date { day }
    }
    struct CourseTotal: Identifiable, Equatable {
        let course: String
        let minutes: Int
        var id: String { course }
    }

    static func minutes(on day: Date, in sessions: [FocusSession], calendar: Calendar = .current) -> Int {
        sessions.filter { calendar.isDate($0.endedAt, inSameDayAs: day) }.map(\.minutes).reduce(0, +)
    }

    /// One total per day, oldest first, including days with no study.
    static func daily(_ sessions: [FocusSession], days: Int, now: Date = Date(), calendar: Calendar = .current) -> [DayTotal] {
        let today = calendar.startOfDay(for: now)
        return (0..<days).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return DayTotal(day: day, minutes: minutes(on: day, in: sessions, calendar: calendar))
        }
    }

    /// Minutes per course, most studied first.
    static func byCourse(_ sessions: [FocusSession]) -> [CourseTotal] {
        Dictionary(grouping: sessions) { $0.course.isEmpty ? "Other" : $0.course }
            .map { CourseTotal(course: $0.key, minutes: $0.value.map(\.minutes).reduce(0, +)) }
            .sorted { $0.minutes != $1.minutes ? $0.minutes > $1.minutes : $0.course < $1.course }
    }

    /// 95 -> "1h 35m"
    static func text(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes)m" : minutes % 60 == 0 ? "\(minutes / 60)h" : "\(minutes / 60)h \(minutes % 60)m"
    }
}
