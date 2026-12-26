//
//  QuizSetupView.swift
//  StudyNova
//
//  Quiz Setup (design doc Feature 8):
//    - choose Individual or Group
//    - set the question count with - / +
//    - Individual: total time with - / + ; Group: time per question
//    - Group: creates a live room with a 6-digit code + QR code
//    - "Score History" opens the history for this quiz
//    - Start
//  Sprint 13 (individual quiz), Sprint 14 (group / live quiz)
//

import SwiftUI

struct QuizSetupView: View {
    let quiz: GeneratedMaterial
    @State private var mode: QuizMode = .individual
    @State private var questionCount: Int
    @State private var totalMinutes = 10
    @State private var secondsPerQuestion = 20
    @State private var shuffle = true
    @State private var startIndividual = false
    @State private var liveSessionId: String?
    @State private var isHosting = false
    @State private var errorMessage: String?

    init(quiz: GeneratedMaterial) {
        self.quiz = quiz
        _questionCount = State(initialValue: min(10, quiz.questions?.count ?? 10))
    }

    private var available: Int { quiz.questions?.count ?? 0 }
    /// Only the owner can host a quiz. One shared in a group is individual for members.
    private var canHost: Bool { quiz.ownerId == (try? FS.uid) }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(quiz.title).font(.title2.bold())
                    Text("From \(quiz.sourceNames.joined(separator: ", "))").font(.footnote).foregroundStyle(.secondary)
                }
                if canHost {
                    Picker("Mode", selection: $mode) {
                        ForEach(QuizMode.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }

            Section("Settings") {
                Stepper(value: $questionCount, in: 1...max(available, 1)) {
                    LabeledContent("Questions", value: "\(questionCount)")
                }
                if mode == .individual {
                    Stepper(value: $totalMinutes, in: 1...60) {
                        LabeledContent("Total time", value: "\(totalMinutes) min")
                    }
                    Toggle("Shuffle questions", isOn: $shuffle)
                } else {
                    Stepper(value: $secondsPerQuestion, in: 5...120, step: 5) {
                        LabeledContent("Time per question", value: "\(secondsPerQuestion) s")
                    }
                }
            }

            if mode == .group {
                Section {
                    Label("Starting creates a room with a 6-digit code and QR code. Classmates, and guests without an account, can join before you begin.",
                          systemImage: "person.3.sequence.fill")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Quiz Setup")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: mode == .individual ? "Start Quiz" : "Create Room",
                          systemImage: "play.fill", isLoading: isHosting) {
                if mode == .individual { startIndividual = true } else { Task { await host() } }
            }
            .disabled(available == 0)
            .padding(Spacing.m)
            .readableWidth()
        }
        .navigationDestination(isPresented: $startIndividual) {
            TakeQuizView(quiz: quiz, questionCount: questionCount, totalSeconds: totalMinutes * 60, shuffle: shuffle)
        }
        .navigationDestination(item: $liveSessionId) { LiveQuizContainer(sessionId: $0) }
        .errorAlert($errorMessage)
    }

    private func host() async {
        isHosting = true
        defer { isHosting = false }
        do {
            let result = try await QuizService().hostLiveQuiz(.init(quizId: quiz.id ?? "", questionCount: questionCount,
                                                                     secondsPerQuestion: secondsPerQuestion, groupId: nil))
            liveSessionId = result.sessionId
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
