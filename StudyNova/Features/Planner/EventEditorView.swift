//
//  EventEditorView.swift
//  StudyNova
//
//  Add or edit a planner event, with an optional reminder. Notification
//  permission is only asked for when the user saves an event that has one.
//  Sprint 17 (study planner)
//

import SwiftUI

@MainActor
@Observable
final class EventEditorViewModel {
    private let original: StudyEvent?
    var title = ""
    var kind: EventKind = .study
    var course = ""
    var startsAt: Date
    var durationMinutes = 60
    var notes = ""
    var reminderMinutes: Int? = 30
    var errorMessage: String?
    var showPermissionNote = false

    var isNew: Bool { original == nil }
    var canSave: Bool { !title.trimmed.isEmpty && title.trimmed.count <= 120 }

    init(event: StudyEvent?, day: Date) {
        original = event
        startsAt = event?.startsAt ?? Self.defaultStart(on: day)
        if let event {
            title = event.title
            kind = event.kind
            course = event.course
            durationMinutes = event.durationMinutes
            notes = event.notes
            reminderMinutes = event.reminderMinutes
        }
    }

    /// The next full hour today, or 4 PM on any other day.
    static func defaultStart(on day: Date, now: Date = Date(), calendar: Calendar = .current) -> Date {
        if calendar.isDate(day, inSameDayAs: now) {
            let hour = calendar.dateInterval(of: .hour, for: now)?.end ?? now
            return hour
        }
        return calendar.date(bySettingHour: 16, minute: 0, second: 0, of: day) ?? day
    }

    /// Returns true when the sheet can close.
    func save() async -> Bool {
        var event = original ?? StudyEvent(title: "", kind: kind, course: "", startsAt: startsAt, durationMinutes: 60,
                                           notes: "", reminderMinutes: nil, isDone: false, createdAt: Date())
        event.title = title.trimmed
        event.kind = kind
        event.course = course.trimmed
        event.startsAt = startsAt
        event.durationMinutes = kind == .deadline ? 0 : durationMinutes
        event.notes = notes.trimmed
        event.reminderMinutes = reminderMinutes

        // Ask before saving, so the reminder can be scheduled as soon as
        // the new event arrives in the planner's live list.
        let remindersAllowed = reminderMinutes == nil ? true : await ReminderService.requestPermission()
        do { try PlannerService().save(event) }
        catch { errorMessage = error.localizedDescription; return false }

        if !remindersAllowed { showPermissionNote = true; return false }
        return true
    }
}

struct EventEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var vm: EventEditorViewModel
    @State private var isSaving = false

    init(event: StudyEvent? = nil, day: Date = Date()) {
        _vm = State(initialValue: EventEditorViewModel(event: event, day: day))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title, e.g. Chapter 4 revision", text: $vm.title)
                    Picker("Type", selection: $vm.kind) {
                        ForEach(EventKind.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
                    }
                    TextField("Course (optional)", text: $vm.course)
                }
                Section {
                    DatePicker(vm.kind == .deadline ? "Due" : "Starts", selection: $vm.startsAt)
                    if vm.kind != .deadline {
                        Stepper("Length: \(vm.durationMinutes) minutes", value: $vm.durationMinutes, in: 15...300, step: 15)
                    }
                    Picker("Reminder", selection: $vm.reminderMinutes) {
                        Text("None").tag(Int?.none)
                        ForEach(StudyEvent.reminderChoices, id: \.minutes) { choice in
                            Text(choice.label).tag(Int?.some(choice.minutes))
                        }
                    }
                }
                Section("Notes") {
                    TextField("What to study, room number…", text: $vm.notes, axis: .vertical).lineLimit(3...8)
                }
            }
            .navigationTitle(vm.isNew ? "New Event" : "Edit Event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        isSaving = true
                        Task {
                            if await vm.save() { dismiss() }
                            isSaving = false
                        }
                    }
                    .disabled(!vm.canSave || isSaving)
                }
            }
            .alert("Reminders are turned off", isPresented: $vm.showPermissionNote) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    dismiss()
                }
                Button("Not Now", role: .cancel) { dismiss() }
            } message: {
                Text("Your event is saved. To get its reminder, allow notifications for Study Nova in Settings.")
            }
            .errorAlert($vm.errorMessage)
        }
    }
}
