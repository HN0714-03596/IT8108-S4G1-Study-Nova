//
//  QuizzesView.swift
//  StudyNova
//
//  Quizzes tab: "Join with a code" for live quizzes, your AI-generated
//  quizzes ("My Quizzes") with your best score, and quizzes shared in
//  your groups ("Group Quizzes"). Links to full quiz history.
//  Sprint 13 (quizzes)
//

import SwiftUI

@MainActor
@Observable
final class QuizzesViewModel {
    var quizzes: [GeneratedMaterial] = []
    var attempts: [QuizAttempt] = []
    var errorMessage: String?

    func listen() async {
        await withTaskGroup(of: Void.self) { tasks in
            tasks.addTask { await self.listenQuizzes() }
            tasks.addTask { await self.listenAttempts() }
        }
    }

    private func listenQuizzes() async {
        do {
            for try await items in try MaterialService().generatedStream() {
                quizzes = items.filter { $0.type == .quiz }
            }
        } catch { errorMessage = error.localizedDescription }
    }

    private func listenAttempts() async {
        do { for try await items in try QuizService().attemptsStream() { attempts = items } }
        catch { errorMessage = error.localizedDescription }
    }

    func best(for quizId: String?) -> QuizAttempt? {
        attempts.filter { $0.quizId == quizId }.max { $0.score < $1.score }
    }
}

struct QuizzesView: View {
    @State private var vm = QuizzesViewModel()
    @State private var joinCode = ""
    @State private var liveSessionId: String?
    @State private var joining = false
    @State private var showScanner = false
    @Environment(SessionStore.self) private var session

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("6-digit quiz code", text: $joinCode)
                            .keyboardType(.numberPad)
                            .textContentType(.oneTimeCode)
                            .onChange(of: joinCode) { _, v in joinCode = String(v.filter(\.isNumber).prefix(6)) }
                        Button { showScanner = true } label: { Image(systemName: "qrcode.viewfinder") }
                            .accessibilityLabel("Scan quiz QR code")
                        Button("Join") { Task { await join(joinCode) } }
                            .buttonStyle(.borderedProminent)
                            .disabled(!Validators.isSixDigitCode(joinCode) || joining)
                    }
                } header: {
                    Text("Join a Live Quiz")
                }

                Section("My Quizzes") {
                    if vm.quizzes.isEmpty {
                        NavigationLink {
                            GenerateView()
                        } label: {
                            Label("Generate your first quiz from your files", systemImage: "wand.and.stars")
                        }
                    }
                    ForEach(vm.quizzes) { quiz in
                        NavigationLink { QuizSetupView(quiz: quiz) } label: {
                            QuizRow(quiz: quiz, best: vm.best(for: quiz.id))
                        }
                    }
                }

            }
            .navigationTitle("Quizzes")
            .task { await vm.listen() }
            .navigationDestination(item: $liveSessionId) { LiveQuizContainer(sessionId: $0) }
            .sheet(isPresented: $showScanner) {
                QRScannerSheet(title: "Scan Quiz QR Code") { code in
                    showScanner = false
                    Task { await join(code) }
                }
            }
            .errorAlert($vm.errorMessage)
        }
    }

    private func join(_ code: String) async {
        joining = true
        defer { joining = false }
        do {
            liveSessionId = try await QuizService().joinLiveQuiz(code: code, displayName: session.user?.name ?? "Player")
            joinCode = ""
        } catch {
            vm.errorMessage = error.localizedDescription
        }
    }
}

struct QuizRow: View {
    let quiz: GeneratedMaterial
    let best: QuizAttempt?
    var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: "checklist").foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Color.typeQuiz.gradient, in: .rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(quiz.title).font(.headline).lineLimit(1)
                Text("\(quiz.questions?.count ?? 0) questions · \(quiz.difficulty.title)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let best {
                Text("\(Int(best.score * 100))%")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(best.score >= 0.7 ? Color.novaSuccess : Color.novaWarning)
                    .accessibilityLabel("Best score \(Int(best.score * 100)) percent")
            }
        }
    }
}
