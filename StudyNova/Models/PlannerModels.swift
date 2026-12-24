//
//  PlannerModels.swift
//  StudyNova
//
//  Study planner: exams, study sessions and deadlines.
//  Firestore layout: users/{uid}/events/{id}
//  Sprint 17 (study planner)
//

import SwiftUI
import FirebaseFirestore

enum EventKind: String, Codable, CaseIterable, Identifiable {
    case exam, study, deadline
    var id: String { rawValue }
    var title: String {
        switch self {
        case .exam: "Exam"
        case .study: "Study session"
        case .deadline: "Deadline"
        }
    }
    var icon: String {
        switch self {
        case .exam: "graduationcap.fill"
        case .study: "book.fill"
        case .deadline: "flag.fill"
        }
    }
    var color: Color {
        switch self {
        case .exam: .novaDanger
        case .study: .novaPrimary
        case .deadline: .novaWarning
        }
    }
}

struct StudyEvent: Codable, Identifiable, Hashable {
    @DocumentID var id: String?
    var title: String
    var kind: EventKind
    var course: String
    var startsAt: Date
    var durationMinutes: Int
    var notes: String
    /// Minutes before the start to remind the user; nil means no reminder.
    var reminderMinutes: Int?
    var isDone: Bool
    var createdAt: Date

    var endsAt: Date { startsAt.addingTimeInterval(Double(durationMinutes) * 60) }
    var reminderDate: Date? { reminderMinutes.map { startsAt.addingTimeInterval(-Double($0) * 60) } }

    static let reminderChoices: [(minutes: Int, label: String)] = [
        (0, "At the start time"), (10, "10 minutes before"), (30, "30 minutes before"),
        (60, "1 hour before"), (1440, "1 day before"), (2880, "2 days before"),
    ]
}

/// Date maths for the month calendar, kept separate so it can be unit-tested.
enum PlannerCalendar {
    /// The days of a month, with nil for the empty squares before day 1.
    static func grid(for month: Date, calendar: Calendar = .current) -> [Date?] {
        guard let start = calendar.dateInterval(of: .month, for: month)?.start,
              let dayCount = calendar.range(of: .day, in: .month, for: month)?.count else { return [] }
        let leading = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        let days = (0..<dayCount).map { calendar.date(byAdding: .day, value: $0, to: start) }
        return Array(repeating: nil, count: leading) + days
    }

    /// Short weekday names, starting on the user's first day of the week.
    static func weekdaySymbols(calendar: Calendar = .current) -> [String] {
        let symbols = calendar.shortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    /// Unfinished events that haven't ended yet, soonest first.
    static func upcoming(_ events: [StudyEvent], now: Date = Date()) -> [StudyEvent] {
        events.filter { !$0.isDone && $0.endsAt >= now }.sorted { $0.startsAt < $1.startsAt }
    }
}
