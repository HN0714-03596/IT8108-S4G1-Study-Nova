//
//  FocusTimer.swift
//  StudyNova
//
//  The Pomodoro timer itself: focus, short break, and a long break after
//  every fourth focus session. It stores the END TIME rather than counting
//  down, so it stays correct while the app is in the background, and saves
//  its state so it survives the app being closed. A local notification
//  tells the user when time is up.
//  Sprint 18 (focus timer)
//

import Foundation
import Observation

@MainActor
@Observable
final class FocusTimer {
    /// One timer for the whole app, so it keeps running while the user
    /// moves between screens.
    static let shared = FocusTimer()

    enum Phase: String, Codable {
        case focus, shortBreak, longBreak
        var title: String {
            switch self {
            case .focus: "Focus"
            case .shortBreak: "Short break"
            case .longBreak: "Long break"
            }
        }
    }
    enum Status: String, Codable { case idle, running, paused }

    /// Everything needed to bring the timer back after a relaunch.
    struct Snapshot: Codable, Equatable {
        var phase: Phase = .focus
        var status: Status = .idle
        var total: TimeInterval = 0
        var endsAt: Date?
        var pausedRemaining: TimeInterval = 0
        var focusCount = 0
        var course = ""
    }

    enum Settings {
        static let focusKey = "focusMinutes", shortKey = "shortBreakMinutes", longKey = "longBreakMinutes", goalKey = "dailyFocusGoal"
        static let focusDefault = 25, shortDefault = 5, longDefault = 15, goalDefault = 60
    }

    private static let snapshotKey = "focusTimerState"
    private static let notificationId = "focus-end"

    private(set) var state = Snapshot()
    /// Goes up each time a phase finishes; the screen plays a haptic for it.
    private(set) var finishedCount = 0
    var errorMessage: String?

    @ObservationIgnored private var watcher: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let notifies: Bool
    @ObservationIgnored private let saveSession: @MainActor (FocusSession) throws -> Void

    /// Tests pass their own defaults and save closure, with notifications off.
    init(defaults: UserDefaults = .standard, notifies: Bool = true, saveSession: @escaping @MainActor (FocusSession) throws -> Void = { try FocusService().save($0) }) {
        self.defaults = defaults
        self.notifies = notifies
        self.saveSession = saveSession
        if let data = defaults.data(forKey: Self.snapshotKey), let saved = try? JSONDecoder().decode(Snapshot.self, from: data) {
            state = saved
        }
    }

    var course: String {
        get { state.course }
        set { state.course = newValue; persist() }
    }

    func duration(of phase: Phase) -> TimeInterval {
        func minutes(_ key: String, _ fallback: Int) -> Double {
            let saved = defaults.integer(forKey: key)
            return Double(saved > 0 ? saved : fallback)
        }
        switch phase {
        case .focus: return minutes(Settings.focusKey, Settings.focusDefault) * 60
        case .shortBreak: return minutes(Settings.shortKey, Settings.shortDefault) * 60
        case .longBreak: return minutes(Settings.longKey, Settings.longDefault) * 60
        }
    }

    func timeLeft(at now: Date = Date()) -> TimeInterval {
        switch state.status {
        case .idle: duration(of: state.phase)
        case .running: max(0, state.endsAt?.timeIntervalSince(now) ?? 0)
        case .paused: state.pausedRemaining
        }
    }

    /// 0 at the start of a phase, 1 at the end.
    func progress(at now: Date = Date()) -> Double {
        guard state.status != .idle, state.total > 0 else { return 0 }
        return min(1, max(0, 1 - timeLeft(at: now) / state.total))
    }

    // MARK: Controls

    func startOrResume(now: Date = Date()) {
        guard state.status != .running else { return }
        let left = timeLeft(at: now)
        if state.status == .idle { state.total = left }
        state.status = .running
        state.endsAt = now.addingTimeInterval(left)
        persist()
        watch()
        notifyAtEnd()
    }

    func pause(now: Date = Date()) {
        guard state.status == .running else { return }
        let left = timeLeft(at: now)
        guard left > 0 else { finishPhase(); return }
        state.pausedRemaining = left
        state.status = .paused
        state.endsAt = nil
        stopWatching()
        persist()
    }

    /// Ends the phase now. A focus session of at least a minute still counts.
    func endEarly(now: Date = Date()) {
        guard state.status != .idle else { return }
        if state.status == .running && timeLeft(at: now) <= 0 { finishPhase(); return }
        let minutes = Int((state.total - timeLeft(at: now)) / 60)
        if state.phase == .focus && minutes >= 1 { save(minutes: minutes, endedAt: now) }
        move(to: .focus)
    }

    func skipBreak() {
        guard state.phase != .focus else { return }
        move(to: .focus)
    }

    /// Called when the app or the timer screen comes back: finishes a phase
    /// that ended in the meantime, or carries on watching a running one.
    func refresh(now: Date = Date()) {
        guard state.status == .running else { return }
        if timeLeft(at: now) <= 0 { finishPhase() } else { watch() }
    }

    /// Used when the user logs out.
    func reset() {
        stopWatching()
        state = Snapshot()
        persist()
    }

    // MARK: Internals

    private func finishPhase() {
        let endedAt = state.endsAt ?? Date()
        if state.phase == .focus {
            save(minutes: max(1, Int((state.total / 60).rounded())), endedAt: endedAt)
            state.focusCount += 1
            move(to: state.focusCount % 4 == 0 ? .longBreak : .shortBreak)
        } else {
            move(to: .focus)
        }
        finishedCount += 1
    }

    /// The next phase waits for the user to press Start.
    private func move(to phase: Phase) {
        stopWatching()
        state.phase = phase
        state.status = .idle
        state.total = 0
        state.endsAt = nil
        state.pausedRemaining = 0
        persist()
    }

    private func save(minutes: Int, endedAt: Date) {
        do { try saveSession(FocusSession(minutes: minutes, course: state.course.trimmed, endedAt: endedAt)) }
        catch { errorMessage = error.localizedDescription }
    }

    private func watch() {
        watcher?.cancel()
        guard let endsAt = state.endsAt else { return }
        watcher = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, endsAt.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            // Finishes the phase, or keeps watching if this woke up early.
            self?.refresh()
        }
    }

    private func stopWatching() {
        watcher?.cancel()
        watcher = nil
        ReminderService.cancel(id: Self.notificationId)
    }

    private func notifyAtEnd() {
        guard notifies, let endsAt = state.endsAt else { return }
        let isFocus = state.phase == .focus
        Task {
            guard await ReminderService.requestPermission() else { return }
            // The timer may have been paused while the permission alert was open.
            guard state.endsAt == endsAt else { return }
            await ReminderService.schedule(id: Self.notificationId, title: isFocus ? "Focus session finished" : "Break is over",
                                           body: isFocus ? "Well done! Time for a break." : "Ready for the next focus session?", at: endsAt)
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: Self.snapshotKey) }
    }
}
