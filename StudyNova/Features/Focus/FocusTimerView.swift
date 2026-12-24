//
//  FocusTimerView.swift
//  StudyNova
//
//  Focus timer screen: progress ring, Start / Pause / End, the course being
//  studied, today's progress towards the daily goal, and settings.
//  Sprint 18 (focus timer)
//

import SwiftUI

struct FocusTimerView: View {
    /// Filled in when opened from a study session in the planner.
    let course: String?

    @Bindable private var timer = FocusTimer.shared
    @AppStorage(FocusTimer.Settings.goalKey) private var goal = FocusTimer.Settings.goalDefault
    // Read here so the screen redraws when a length changes in settings.
    @AppStorage(FocusTimer.Settings.focusKey) private var focusMinutes = FocusTimer.Settings.focusDefault
    @AppStorage(FocusTimer.Settings.shortKey) private var shortMinutes = FocusTimer.Settings.shortDefault
    @AppStorage(FocusTimer.Settings.longKey) private var longMinutes = FocusTimer.Settings.longDefault
    @Environment(\.scenePhase) private var scenePhase
    @State private var sessions: [FocusSession] = []
    @State private var showSettings = false
    @State private var confirmEnd = false

    private var isBreak: Bool { timer.state.phase != .focus }
    private var tint: Color { isBreak ? .novaSuccess : .novaPrimary }

    init(course: String? = nil) { self.course = course }

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.l) {
                ring.id([focusMinutes, shortMinutes, longMinutes])
                sessionDots
                controls
                if !isBreak {
                    NovaTextField(label: "What are you studying?", text: $timer.course, prompt: "Course or topic (optional)")
                }
                todayCard
            }
            .padding(Spacing.m)
            .readableWidth()
        }
        .background(Color.novaBackground)
        .navigationTitle("Focus Timer")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                NavigationLink { FocusStatsView() } label: { Label("Study Time", systemImage: "chart.bar.fill") }
                Button("Timer Settings", systemImage: "slider.horizontal.3") { showSettings = true }
                    .disabled(timer.state.status != .idle)
            }
        }
        .sheet(isPresented: $showSettings) { FocusSettingsView() }
        .confirmationDialog("End this session?", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("End Session", role: .destructive) { timer.endEarly() }
        } message: {
            Text("The minutes you have already studied are saved.")
        }
        .onAppear {
            timer.refresh()
            if let course, !course.isEmpty, timer.state.status == .idle { timer.course = course }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { timer.refresh() } }
        .sensoryFeedback(.success, trigger: timer.finishedCount)
        .task {
            do { for try await items in try FocusService().recentStream() { sessions = items } }
            catch { timer.errorMessage = error.localizedDescription }
        }
        .errorAlert($timer.errorMessage)
    }

    private var ring: some View {
        TimelineView(.animation(minimumInterval: 0.25, paused: timer.state.status != .running)) { context in
            let left = Int(timer.timeLeft(at: context.date).rounded(.up))
            ZStack {
                Circle().stroke(tint.opacity(0.15), lineWidth: 16)
                Circle()
                    .trim(from: 0, to: 1 - timer.progress(at: context.date))
                    .stroke(tint, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: Spacing.xs) {
                    Text(timer.state.phase.title).font(.headline).foregroundStyle(tint)
                    Text(String(format: "%02d:%02d", left / 60, left % 60))
                        .font(.system(size: 60, weight: .bold, design: .rounded).monospacedDigit())
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                    if timer.state.status == .paused {
                        Text("Paused").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(Spacing.l)
            }
            .frame(maxWidth: 280)
            .aspectRatio(1, contentMode: .fit)
            .padding(Spacing.m)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(timer.state.phase.title)
            .accessibilityValue("\(left / 60) minutes \(left % 60) seconds left")
        }
    }

    /// Four dots: how many focus sessions until the long break.
    private var sessionDots: some View {
        let done = timer.state.phase == .longBreak ? 4 : timer.state.focusCount % 4
        return HStack(spacing: Spacing.s) {
            ForEach(0..<4, id: \.self) { index in
                Image(systemName: index < done ? "circle.fill" : "circle").font(.caption).foregroundStyle(tint)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(done) of 4 focus sessions before a long break")
    }

    @ViewBuilder
    private var controls: some View {
        switch timer.state.status {
        case .idle:
            PrimaryButton(title: isBreak ? "Start Break" : "Start Focus", systemImage: "play.fill") { timer.startOrResume() }
            if isBreak { SecondaryButton(title: "Skip Break", systemImage: "forward.fill") { timer.skipBreak() } }
        case .running:
            HStack(spacing: Spacing.m) {
                SecondaryButton(title: "End", systemImage: "stop.fill") { end() }
                PrimaryButton(title: "Pause", systemImage: "pause.fill") { timer.pause() }
            }
        case .paused:
            HStack(spacing: Spacing.m) {
                SecondaryButton(title: "End", systemImage: "stop.fill") { end() }
                PrimaryButton(title: "Resume", systemImage: "play.fill") { timer.startOrResume() }
            }
        }
    }

    private func end() {
        if isBreak { timer.endEarly() } else { confirmEnd = true }
    }

    private var todayCard: some View {
        let today = FocusStats.minutes(on: Date(), in: sessions)
        return NovaCard {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack {
                    Label("Today", systemImage: "target").font(.headline)
                    Spacer()
                    Text("\(FocusStats.text(today)) of \(FocusStats.text(goal))").font(.subheadline.monospacedDigit())
                }
                ProgressView(value: Double(min(today, goal)), total: Double(max(goal, 1)))
                    .tint(today >= goal ? Color.novaSuccess : Color.novaPrimary)
                Text(today >= goal ? "Daily goal reached. Great work!" : "\(FocusStats.text(goal - today)) to go")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Session lengths and the daily goal, kept on the device.
struct FocusSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(FocusTimer.Settings.focusKey) private var focus = FocusTimer.Settings.focusDefault
    @AppStorage(FocusTimer.Settings.shortKey) private var short = FocusTimer.Settings.shortDefault
    @AppStorage(FocusTimer.Settings.longKey) private var long = FocusTimer.Settings.longDefault
    @AppStorage(FocusTimer.Settings.goalKey) private var goal = FocusTimer.Settings.goalDefault

    var body: some View {
        NavigationStack {
            Form {
                Section("Session lengths") {
                    Stepper("Focus: \(focus) min", value: $focus, in: 5...90, step: 5)
                    Stepper("Short break: \(short) min", value: $short, in: 1...15)
                    Stepper("Long break: \(long) min", value: $long, in: 5...45, step: 5)
                }
                Section {
                    Stepper("Daily goal: \(FocusStats.text(goal))", value: $goal, in: 15...480, step: 15)
                } footer: {
                    Text("A long break comes after every 4 focus sessions.")
                }
            }
            .navigationTitle("Timer Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview { NavigationStack { FocusTimerView() } }
