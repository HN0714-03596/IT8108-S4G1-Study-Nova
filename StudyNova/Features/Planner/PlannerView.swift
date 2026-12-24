//
//  PlannerView.swift
//  StudyNova
//
//  Study planner: a month calendar with a dot for each kind of event, the
//  selected day's events and everything coming up. Tap an event to edit it,
//  tap its circle to mark it done, or swipe to delete.
//  Sprint 17 (study planner)
//

import SwiftUI

@MainActor
@Observable
final class PlannerViewModel {
    var events: [StudyEvent] = []
    var month = Date()
    var selectedDay = Calendar.current.startOfDay(for: Date())
    var errorMessage: String?

    func events(on day: Date) -> [StudyEvent] {
        events.filter { Calendar.current.isDate($0.startsAt, inSameDayAs: day) }
    }

    /// Coming up after the selected day's own section.
    var upcoming: [StudyEvent] {
        Array(PlannerCalendar.upcoming(events).filter { !Calendar.current.isDate($0.startsAt, inSameDayAs: selectedDay) }.prefix(10))
    }

    func listen() async {
        do {
            for try await items in try PlannerService().eventsStream() {
                events = items
                await ReminderService.sync(items)
            }
        } catch { errorMessage = error.localizedDescription }
    }

    func moveMonth(by value: Int) {
        month = Calendar.current.date(byAdding: .month, value: value, to: month) ?? month
    }

    func goToToday() {
        month = Date()
        selectedDay = Calendar.current.startOfDay(for: Date())
    }

    func toggleDone(_ event: StudyEvent) async {
        do { try await PlannerService().setDone(!event.isDone, for: event) }
        catch { errorMessage = error.localizedDescription }
    }

    func delete(_ event: StudyEvent) async {
        do { try await PlannerService().delete(event) }
        catch { errorMessage = error.localizedDescription }
    }
}

struct PlannerView: View {
    @State private var vm = PlannerViewModel()
    @State private var showNew = false
    @State private var editing: StudyEvent?
    @State private var focusEvent: StudyEvent?

    var body: some View {
        List {
            Section { MonthCalendar(vm: vm) }

            Section(vm.selectedDay.formatted(date: .complete, time: .omitted)) {
                let dayEvents = vm.events(on: vm.selectedDay)
                if dayEvents.isEmpty {
                    Text("Nothing planned for this day.").foregroundStyle(.secondary)
                }
                ForEach(dayEvents) { row($0, showsDate: false) }
            }

            if !vm.upcoming.isEmpty {
                Section("Coming up") {
                    ForEach(vm.upcoming) { row($0, showsDate: true) }
                }
            }
        }
        .navigationTitle("Study Planner")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Today") { vm.goToToday() }
                Button("Add Event", systemImage: "plus") { showNew = true }
            }
        }
        .sheet(isPresented: $showNew) { EventEditorView(day: vm.selectedDay) }
        .sheet(item: $editing) { EventEditorView(event: $0) }
        .navigationDestination(item: $focusEvent) { FocusTimerView(course: $0.course.isEmpty ? $0.title : $0.course) }
        .task { await vm.listen() }
        .errorAlert($vm.errorMessage)
    }

    private func focusButton(_ event: StudyEvent) -> some View {
        Button("Start Focus", systemImage: "timer") { focusEvent = event }.tint(Color.novaSuccess)
    }

    private func row(_ event: StudyEvent, showsDate: Bool) -> some View {
        EventRow(event: event, showsDate: showsDate) {
            Task { await vm.toggleDone(event) }
        } onOpen: {
            editing = event
        }
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) { Task { await vm.delete(event) } }
        }
        .swipeActions(edge: .leading) {
            if event.kind == .study && !event.isDone { focusButton(event) }
        }
        .contextMenu {
            if event.kind == .study && !event.isDone { focusButton(event) }
            Button("Edit", systemImage: "pencil") { editing = event }
            Button("Delete", systemImage: "trash", role: .destructive) { Task { await vm.delete(event) } }
        }
    }
}

struct EventRow: View {
    let event: StudyEvent
    let showsDate: Bool
    let onToggle: () -> Void
    let onOpen: () -> Void

    private var when: String {
        event.startsAt.formatted(date: showsDate ? .abbreviated : .omitted, time: .shortened)
    }

    var body: some View {
        HStack(spacing: Spacing.s) {
            Button(action: onToggle) {
                Image(systemName: event.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(event.isDone ? Color.novaSuccess : .secondary)
                    .frame(minWidth: Spacing.minTap, minHeight: Spacing.minTap)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(event.isDone ? "Mark \(event.title) as not done" : "Mark \(event.title) as done")

            Button(action: onOpen) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title).font(.headline).strikethrough(event.isDone)
                        Text([when, event.course].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Label(event.kind.title, systemImage: event.kind.icon)
                        .labelStyle(.iconOnly)
                        .foregroundStyle(event.kind.color)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the event to edit it")
        }
    }
}

/// Month grid. Each day shows a dot for every kind of event it has.
struct MonthCalendar: View {
    @Bindable var vm: PlannerViewModel
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        VStack(spacing: Spacing.s) {
            HStack {
                Button { vm.moveMonth(by: -1) } label: {
                    Image(systemName: "chevron.left").frame(minWidth: Spacing.minTap, minHeight: Spacing.minTap)
                }
                .accessibilityLabel("Previous month")
                Spacer()
                Text(vm.month.formatted(.dateTime.month(.wide).year())).font(.headline)
                Spacer()
                Button { vm.moveMonth(by: 1) } label: {
                    Image(systemName: "chevron.right").frame(minWidth: Spacing.minTap, minHeight: Spacing.minTap)
                }
                .accessibilityLabel("Next month")
            }

            LazyVGrid(columns: columns, spacing: Spacing.xs) {
                ForEach(Array(PlannerCalendar.weekdaySymbols().enumerated()), id: \.offset) { _, name in
                    Text(name).font(.caption2).foregroundStyle(.secondary).accessibilityHidden(true)
                }
                ForEach(Array(PlannerCalendar.grid(for: vm.month).enumerated()), id: \.offset) { _, day in
                    if let day { dayButton(day) } else { Color.clear.frame(height: Spacing.minTap) }
                }
            }
        }
        .buttonStyle(.borderless)
        .frame(maxWidth: Spacing.formMaxWidth)
        .frame(maxWidth: .infinity)
    }

    private func dayButton(_ day: Date) -> some View {
        let calendar = Calendar.current
        let isSelected = calendar.isDate(day, inSameDayAs: vm.selectedDay)
        let isToday = calendar.isDateInToday(day)
        let events = vm.events(on: day)
        let kinds = EventKind.allCases.filter { kind in events.contains { $0.kind == kind } }

        return Button { vm.selectedDay = day } label: {
            VStack(spacing: 2) {
                Text("\(calendar.component(.day, from: day))")
                    .font(.callout.monospacedDigit().weight(isToday ? .bold : .regular))
                    .foregroundStyle(isSelected ? .white : isToday ? Color.novaPrimary : .primary)
                HStack(spacing: 2) {
                    ForEach(kinds) { kind in
                        Circle().fill(isSelected ? .white : kind.color).frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: Spacing.minTap)
            .background(isSelected ? Color.novaPrimary : .clear, in: .rect(cornerRadius: 10))
            .contentShape(.rect)
        }
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
        .accessibilityValue(events.isEmpty ? "No events" : events.count == 1 ? "1 event" : "\(events.count) events")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview { NavigationStack { PlannerView() } }
