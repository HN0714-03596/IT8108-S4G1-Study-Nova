//
//  QuizHistoryView.swift
//  StudyNova
//
//  Quiz History (design doc Feature 15): summary stats, a Swift Charts
//  bar chart of recent scores, and every attempt with its quiz name,
//  date, duration, type, score and (for group quizzes) rank.
//  Can show all quizzes or one quiz only ("Score History").
//  Sprint 15 (history + achievements)
//

import SwiftUI
import Charts

struct QuizHistoryView: View {
    var quizId: String? = nil
    var title: String? = nil
    @State private var attempts: [QuizAttempt] = []
    @State private var errorMessage: String?

    private var average: Double {
        attempts.isEmpty ? 0 : attempts.map(\.score).reduce(0, +) / Double(attempts.count)
    }
    private var best: Double { attempts.map(\.score).max() ?? 0 }

    var body: some View {
        List {
            Section {
                HStack(spacing: Spacing.m) {
                    StatTile(value: "\(attempts.count)", label: "Attempts")
                    StatTile(value: "\(Int(average * 100))%", label: "Average")
                    StatTile(value: "\(Int(best * 100))%", label: "Best")
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            if attempts.count >= 2 {
                Section("Recent scores") {
                    Chart(attempts.prefix(10).reversed()) { attempt in
                        BarMark(
                            x: .value("Date", attempt.createdAt, unit: .hour),
                            y: .value("Score", attempt.score * 100)
                        )
                        .foregroundStyle(attempt.score >= 0.7 ? Color.novaSuccess : Color.novaWarning)
                        .cornerRadius(6)
                    }
                    .chartYScale(domain: 0...100)
                    .chartYAxis { AxisMarks(values: [0, 50, 100]) }
                    .chartYAxisLabel("Score %")
                    .frame(height: 180)
                    .accessibilityLabel("Bar chart of your last \(min(attempts.count, 10)) scores")
                }
            }

            Section("Attempts") {
                if attempts.isEmpty {
                    Text("No attempts yet. Finish a quiz to see it here.").foregroundStyle(.secondary)
                }
                ForEach(attempts) { attempt in
                    AttemptRow(attempt: attempt)
                }
            }
        }
        .navigationTitle(title.map { "\($0)" } ?? "Quiz History")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do { for try await items in try QuizService().attemptsStream(quizId: quizId) { attempts = items } }
            catch { errorMessage = error.localizedDescription }
        }
        .errorAlert($errorMessage)
    }
}

struct AttemptRow: View {
    let attempt: QuizAttempt
    var body: some View {
        HStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(attempt.quizTitle).font(.headline).lineLimit(1)
                Text("\(attempt.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(Duration.seconds(attempt.durationSeconds).formatted(.units(allowed: [.minutes, .seconds], width: .narrow)))")
                    .font(.caption).foregroundStyle(.secondary)
                HStack(spacing: Spacing.xs) {
                    Text(attempt.mode.title)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.novaPrimary.opacity(0.12), in: .capsule)
                    if let rank = attempt.rank, let players = attempt.players {
                        Text("Rank \(rank) of \(players)").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text("\(Int(attempt.score * 100))%").font(.title3.bold().monospacedDigit())
                    .foregroundStyle(attempt.score >= 0.7 ? Color.novaSuccess : Color.novaWarning)
                Text("\(attempt.correct)/\(attempt.total)").font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
