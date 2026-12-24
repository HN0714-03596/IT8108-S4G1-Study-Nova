//
//  PlannerTests.swift
//  StudyNovaTests
//
//  Calendar grid, upcoming events, reminder times and default start time.
//  Sprint 17 (study planner)
//

import Testing
import Foundation
@testable import StudyNova

@MainActor
struct PlannerTests {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Bahrain")!
        c.firstWeekday = 1   // Sunday
        return c
    }
    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }
    private func event(_ title: String, at start: Date, done: Bool = false, reminder: Int? = nil) -> StudyEvent {
        StudyEvent(title: title, kind: .study, course: "", startsAt: start, durationMinutes: 60, notes: "",
                   reminderMinutes: reminder, isDone: done, createdAt: start)
    }

    @Test func monthGridStartsOnTheRightWeekday() {
        // 1 January 2027 is a Friday: five empty squares, then 31 days.
        let grid = PlannerCalendar.grid(for: date(2027, 1, 15), calendar: calendar)
        #expect(grid.prefix(5).allSatisfy { $0 == nil })
        #expect(grid.count == 36)
        #expect(grid[5] == date(2027, 1, 1))
    }

    @Test func upcomingSkipsDoneAndPast() {
        let now = date(2027, 1, 10, 12)
        let events = [event("Later", at: date(2027, 1, 12)), event("Past", at: date(2027, 1, 9)),
                      event("Done", at: date(2027, 1, 11), done: true), event("Running", at: date(2027, 1, 10, 11, 30))]
        #expect(PlannerCalendar.upcoming(events, now: now).map(\.title) == ["Running", "Later"])
    }

    @Test func reminderIsBeforeTheStart() {
        let e = event("Exam", at: date(2027, 1, 10, 9), reminder: 60)
        #expect(e.reminderDate == date(2027, 1, 10, 8))
        #expect(event("No reminder", at: date(2027, 1, 10)).reminderDate == nil)
    }

    @Test func defaultStartTimes() {
        let now = date(2027, 1, 10, 14, 20)
        #expect(EventEditorViewModel.defaultStart(on: now, now: now, calendar: calendar) == date(2027, 1, 10, 15))
        #expect(EventEditorViewModel.defaultStart(on: date(2027, 1, 12), now: now, calendar: calendar) == date(2027, 1, 12, 16))
    }
}
