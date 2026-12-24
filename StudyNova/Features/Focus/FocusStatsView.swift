//
//  FocusStatsView.swift
//  StudyNova
//
//  Study time: totals, a Swift Charts bar chart of the last 7 or 30 days
//  with the daily goal as a line, and minutes per course.
//  Sprint 18 (focus timer)
//

import SwiftUI
import Charts

struct FocusStatsView: View {
    @AppStorage(FocusTimer.Settings.goalKey) private var goal = FocusTimer.Settings.goalDefault
    @State private var sessions: [FocusSession] = []
    @State private var days = 7
    @State private var errorMessage: String?

    private var totals: [FocusStats.DayTotal] { FocusStats.daily(sessions, days: days) }
    private var visibleSessions: [FocusSession] {
        guard let first = totals.first?.day else { return [] }
        return sessions.filter { $0.endedAt >= first }
    }

    var body: some View {
        let totals = self.totals
        let sum = totals.map(\.minutes).reduce(0, +)
        List {
            Section {
                Picker("Period", selection: $days) {
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

                HStack(spacing: Spacing.m) {
                    StatTile(value: FocusStats.text(sum), label: "Total")
                    StatTile(value: FocusStats.text(sum / max(days, 1)), label: "Daily average")
                    StatTile(value: "\(totals.filter { $0.minutes >= goal }.count)", label: "Goals reached")
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            if sum == 0 {
                ContentUnavailableView("No study time yet", systemImage: "timer",
                                       description: Text("Finish a focus session to see your progress here."))
            } else {
                Section("Minutes per day") {
                    Chart {
                        ForEach(totals) { total in
                            BarMark(x: .value("Day", total.day, unit: .day), y: .value("Minutes", total.minutes))
                                .foregroundStyle(total.minutes >= goal ? Color.novaSuccess : Color.novaPrimary)
                                .cornerRadius(4)
                                .accessibilityLabel(total.day.formatted(date: .abbreviated, time: .omitted))
                                .accessibilityValue("\(total.minutes) minutes")
                        }
                        RuleMark(y: .value("Goal", goal))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .foregroundStyle(.secondary)
                            .annotation(position: .top, alignment: .trailing) {
                                Text("Goal").font(.caption2).foregroundStyle(.secondary)
                            }
                    }
                    .frame(height: 200)
                }

                Section("By course") {
                    ForEach(FocusStats.byCourse(visibleSessions)) { item in
                        LabeledContent(item.course, value: FocusStats.text(item.minutes))
                    }
                }
            }
        }
        .navigationTitle("Study Time")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do { for try await items in try FocusService().recentStream() { sessions = items } }
            catch { errorMessage = error.localizedDescription }
        }
        .errorAlert($errorMessage)
    }
}

#Preview { NavigationStack { FocusStatsView() } }
