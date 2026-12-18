//
//  TakeQuizView.swift
//  StudyNova
//
//  Individual quiz (design doc Feature 9): one multiple-choice question at
//  a time with a progress bar and a countdown for the whole quiz. After
//  tapping an answer the correct one turns green and a wrong pick turns
//  red (with a ✓ / ✗ icon so colour isn't the only signal), plus the AI's
//  explanation. At the end the attempt is saved to Quiz History.
//  Sprint 13 (quizzes)
//

import SwiftUI

@MainActor
@Observable
final class TakeQuizViewModel {
    let quiz: GeneratedMaterial
    let questions: [QuizQuestion]
    let totalSeconds: Int
    var index = 0
    var selected: Int?
    var correctCount = 0
    var secondsLeft: Int
    var finished = false
    private let startedAt = Date()
    private var timer: Task<Void, Never>?

    init(quiz: GeneratedMaterial, questionCount: Int, totalSeconds: Int, shuffle: Bool) {
        self.quiz = quiz
        let all = quiz.questions ?? []
        self.questions = Array((shuffle ? all.shuffled() : all).prefix(questionCount))
        self.totalSeconds = totalSeconds
        self.secondsLeft = totalSeconds
    }

    var current: QuizQuestion? { index < questions.count ? questions[index] : nil }
    var progress: Double { Double(index) / Double(max(questions.count, 1)) }
    var timeText: String { String(format: "%d:%02d", secondsLeft / 60, secondsLeft % 60) }

    func startTimer() {
        timer?.cancel()
        timer = Task {
            while !Task.isCancelled && secondsLeft > 0 && !finished {
                try? await Task.sleep(for: .seconds(1))
                secondsLeft -= 1
            }
            if secondsLeft <= 0 { await finish() }
        }
    }

    func choose(_ option: Int) {
        guard selected == nil, let q = current else { return }
        selected = option
        if option == q.correctIndex { correctCount += 1 }
    }

    func next() async {
        selected = nil
        index += 1
        if index >= questions.count { await finish() }
    }

    func finish() async {
        guard !finished else { return }
        finished = true
        timer?.cancel()
        let attempt = QuizAttempt(quizId: quiz.id ?? "", quizTitle: quiz.title, mode: .individual,
                                  correct: correctCount, total: questions.count,
                                  durationSeconds: Int(Date().timeIntervalSince(startedAt)), createdAt: Date())
        try? await QuizService().saveAttempt(attempt)
    }
}

struct TakeQuizView: View {
    @State private var vm: TakeQuizViewModel
    @Environment(\.dismiss) private var dismiss

    init(quiz: GeneratedMaterial, questionCount: Int, totalSeconds: Int, shuffle: Bool) {
        _vm = State(initialValue: TakeQuizViewModel(quiz: quiz, questionCount: questionCount, totalSeconds: totalSeconds, shuffle: shuffle))
    }

    var body: some View {
        Group {
            if vm.finished {
                QuizResultView(correct: vm.correctCount, total: vm.questions.count, title: vm.quiz.title,
                               quizId: vm.quiz.id) { dismiss() }
            } else if let question = vm.current {
                questionView(question)
            }
        }
        .navigationTitle("Question \(min(vm.index + 1, vm.questions.count)) of \(vm.questions.count)")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(!vm.finished)
        .toolbar {
            if !vm.finished {
                ToolbarItem(placement: .cancellationAction) {
                    Button("End") { Task { await vm.finish() } }
                }
                ToolbarItem(placement: .primaryAction) {
                    Label(vm.timeText, systemImage: "timer")
                        .labelStyle(.titleAndIcon)
                        .monospacedDigit()
                        .foregroundStyle(vm.secondsLeft < 30 ? Color.novaDanger : .primary)
                        .accessibilityLabel("\(vm.secondsLeft) seconds left")
                }
            }
        }
        .onAppear { vm.startTimer() }
        .sensoryFeedback(trigger: vm.selected) { _, new in
            guard let new, let q = vm.current else { return nil }
            return new == q.correctIndex ? .success : .error
        }
    }

    private func questionView(_ q: QuizQuestion) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                ProgressView(value: vm.progress)
                Text(q.prompt).font(.title3.weight(.semibold))
                VStack(spacing: Spacing.m) {
                    ForEach(Array(q.options.enumerated()), id: \.offset) { i, option in
                        AnswerOptionButton(text: option, letter: ["A", "B", "C", "D"][min(i, 3)],
                                           state: state(for: i, q)) { vm.choose(i) }
                    }
                }
                if vm.selected != nil {
                    NovaCard {
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            Text(vm.selected == q.correctIndex ? "Correct!" : "Not quite")
                                .font(.headline)
                                .foregroundStyle(vm.selected == q.correctIndex ? Color.novaSuccess : Color.novaDanger)
                            Text(q.explanation).font(.subheadline)
                        }
                    }
                    PrimaryButton(title: vm.index + 1 == vm.questions.count ? "See Results" : "Next Question") {
                        Task { await vm.next() }
                    }
                }
            }
            .padding(Spacing.l)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
            .animation(.snappy, value: vm.selected)
        }
    }

    private func state(for i: Int, _ q: QuizQuestion) -> AnswerOptionButton.OptionState {
        guard let selected = vm.selected else { return .idle }
        if i == q.correctIndex { return .correct }
        if i == selected { return .wrong }
        return .dimmed
    }
}

struct AnswerOptionButton: View {
    enum OptionState { case idle, correct, wrong, dimmed }
    let text: String
    let letter: String
    let state: OptionState
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.m) {
                Text(letter).font(.headline).frame(width: 32, height: 32)
                    .background(.secondary.opacity(0.15), in: .circle)
                Text(text).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                switch state {
                case .correct: Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.novaSuccess)
                case .wrong: Image(systemName: "xmark.circle.fill").foregroundStyle(Color.novaDanger)
                default: EmptyView()
                }
            }
            .padding(Spacing.m)
            .frame(minHeight: 56)
            .background(background, in: .rect(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(border, lineWidth: 2))
            .opacity(state == .dimmed ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .disabled(state != .idle)
        .accessibilityLabel("\(letter). \(text)")
        .accessibilityValue(state == .correct ? "Correct answer" : state == .wrong ? "Your answer, wrong" : "")
    }

    private var background: Color {
        switch state {
        case .correct: .novaSuccess.opacity(0.15)
        case .wrong: .novaDanger.opacity(0.15)
        default: .novaCard
        }
    }
    private var border: Color {
        switch state {
        case .correct: .novaSuccess
        case .wrong: .novaDanger
        default: .clear
        }
    }
}

struct QuizResultView: View {
    let correct: Int, total: Int, title: String
    let quizId: String?
    var onDone: () -> Void

    private var score: Double { total == 0 ? 0 : Double(correct) / Double(total) }

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.l) {
                ZStack {
                    Circle().stroke(.secondary.opacity(0.2), lineWidth: 16)
                    Circle().trim(from: 0, to: score)
                        .stroke(score >= 0.7 ? Color.novaSuccess : Color.novaWarning, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack {
                        Text("\(Int(score * 100))%").font(.largeTitle.bold().monospacedDigit())
                        Text("\(correct) of \(total)").foregroundStyle(.secondary)
                    }
                }
                .frame(width: 180, height: 180)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Score \(Int(score * 100)) percent, \(correct) of \(total) correct")

                Text(score == 1 ? "Perfect score! 🏆" : score >= 0.7 ? "Great work!" : "Keep practising!")
                    .font(.title2.bold())
                Text(title).foregroundStyle(.secondary)

                PrimaryButton(title: "Done", action: onDone)
            }
            .padding(Spacing.l)
            .readableWidth()
        }
    }
}
