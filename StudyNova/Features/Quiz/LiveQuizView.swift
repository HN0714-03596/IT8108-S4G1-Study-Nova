//
//  LiveQuizView.swift
//  StudyNova
//
//  The Kahoot-style live group quiz. One screen that follows the session
//  document in real time:
//    lobby    -> host sees the room code + QR and the players joining
//    question -> everyone sees the question, coloured answer tiles and
//                a countdown; players tap an answer (scored on the server,
//                faster correct answers earn more points)
//    reveal   -> correct answer highlighted, current top 5
//    finished -> podium + full leaderboard (design doc Feature 10)
//  The host drives it with Start / Reveal / Next / End.
//  Sprint 14 (live group quiz)
//

import SwiftUI

@MainActor
@Observable
final class LiveQuizViewModel {
    let sessionId: String
    var session: LiveSession?
    var players: [LivePlayer] = []
    var myAnswer: Int?
    var answeredQuestion: Int?
    var secondsLeft = 0
    var errorMessage: String?
    private var countdown: Task<Void, Never>?
    private var savedResult = false

    init(sessionId: String) { self.sessionId = sessionId }

    func isHost(_ uid: String?) -> Bool { session?.hostId == uid }
    var question: QuizQuestion? {
        guard let s = session, s.currentIndex < s.questions.count else { return nil }
        return s.questions[s.currentIndex]
    }
    var answeredCount: Int { players.filter { $0.lastAnsweredQuestion == session?.currentIndex }.count }

    func listen(uid: String?) async {
        await withTaskGroup(of: Void.self) { tasks in
            tasks.addTask { await self.listenSession(uid: uid) }
            tasks.addTask { await self.listenPlayers() }
        }
    }

    private func listenSession(uid: String?) async {
        do {
            for try await s in QuizService().sessionStream(sessionId) {
                let previousIndex = session?.currentIndex
                let previousStatus = session?.status
                session = s
                if s?.status == .question && (previousIndex != s?.currentIndex || previousStatus != .question) {
                    myAnswer = nil
                    startCountdown()
                }
                if s?.status == .finished { await saveResultIfNeeded(uid: uid) }
            }
        } catch { errorMessage = error.localizedDescription }
    }

    private func listenPlayers() async {
        do { for try await p in QuizService().playersStream(sessionId) { players = p } }
        catch { errorMessage = error.localizedDescription }
    }

    private func startCountdown() {
        countdown?.cancel()
        guard let s = session else { return }
        let started = s.questionStartedAt ?? Date()
        countdown = Task {
            while !Task.isCancelled {
                let left = s.secondsPerQuestion - Int(Date().timeIntervalSince(started))
                secondsLeft = max(0, left)
                if left <= 0 { break }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    func answer(_ index: Int) async {
        guard myAnswer == nil, let s = session, s.status == .question, secondsLeft > 0 else { return }
        myAnswer = index
        do { try await QuizService().submitAnswer(sessionId: sessionId, questionIndex: s.currentIndex, answerIndex: index) }
        catch { errorMessage = error.localizedDescription; myAnswer = nil }
    }

    func control(_ action: String) async {
        do { try await QuizService().control(sessionId: sessionId, action: action) }
        catch { errorMessage = error.localizedDescription }
    }

    /// Players with an account get the result in their Quiz History.
    private func saveResultIfNeeded(uid: String?) async {
        guard !savedResult, let uid, let s = session, s.hostId != uid,
              let me = players.first(where: { $0.id == uid }), !me.isGuest else { return }
        savedResult = true
        let rank = (players.firstIndex(where: { $0.id == uid }) ?? 0) + 1
        let attempt = QuizAttempt(quizId: s.quizId, quizTitle: s.quizTitle, mode: .group, correct: me.correct,
                                  total: s.questions.count, durationSeconds: s.questions.count * s.secondsPerQuestion,
                                  rank: rank, players: players.count, createdAt: Date())
        try? await QuizService().saveAttempt(attempt)
    }
}

struct LiveQuizContainer: View {
    let sessionId: String
    @Environment(SessionStore.self) private var store
    @State private var vm: LiveQuizViewModel

    init(sessionId: String) {
        self.sessionId = sessionId
        _vm = State(initialValue: LiveQuizViewModel(sessionId: sessionId))
    }

    var body: some View {
        Group {
            if let session = vm.session {
                switch session.status {
                case .lobby: lobby(session)
                case .question: questionScreen(session)
                case .reveal: revealScreen(session)
                case .finished: LeaderboardView(session: session, players: vm.players, myId: store.uid)
                }
            } else {
                ProgressView("Joining…")
            }
        }
        .animation(.snappy, value: vm.session?.status)
        .navigationTitle(vm.session?.quizTitle ?? "Live Quiz")
        .navigationBarTitleDisplayMode(.inline)
        .task { await vm.listen(uid: store.uid) }
        .errorAlert($vm.errorMessage)
    }

    // MARK: Lobby

    private func lobby(_ s: LiveSession) -> some View {
        ScrollView {
            VStack(spacing: Spacing.l) {
                if vm.isHost(store.uid) {
                    Text("Join at Study Nova with code").font(.headline).foregroundStyle(.secondary)
                    Text(s.code.map(String.init).joined(separator: " "))
                        .font(.system(size: 48, weight: .bold, design: .rounded).monospacedDigit())
                    QRCodeView(text: "studynova://live?code=\(s.code)").frame(width: 200, height: 200)
                        .accessibilityLabel("QR code to join this quiz")
                } else {
                    NovaLogo().frame(width: 100, height: 100)
                    Text("You're in!").font(.largeTitle.bold())
                    Text("Waiting for \(s.hostName) to start…").foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text("Players (\(vm.players.count))").font(.headline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120))], spacing: Spacing.s) {
                        ForEach(vm.players) { p in
                            HStack {
                                AvatarView(name: p.name, size: 28, color: p.isGuest ? .gray : .novaPrimary)
                                Text(p.name).lineLimit(1)
                            }
                            .padding(Spacing.s)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.novaCard, in: .capsule)
                            .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .animation(.spring, value: vm.players.count)
                }

                if vm.isHost(store.uid) {
                    PrimaryButton(title: "Start Game · \(vm.players.count) players", systemImage: "play.fill") {
                        Task { await vm.control("start") }
                    }
                    .disabled(vm.players.isEmpty)
                }
            }
            .padding(Spacing.l)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: Question

    private func questionScreen(_ s: LiveSession) -> some View {
        VStack(spacing: Spacing.m) {
            HStack {
                Text("Question \(s.currentIndex + 1) of \(s.questions.count)").font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(vm.secondsLeft)")
                    .font(.title2.bold().monospacedDigit())
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(vm.secondsLeft <= 5 ? Color.novaDanger : Color.novaAccent))
                    .foregroundStyle(.white)
                    .accessibilityLabel("\(vm.secondsLeft) seconds left")
            }
            Text(vm.question?.prompt ?? "").font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 100)
                .padding(Spacing.m)
                .background(Color.novaCard, in: .rect(cornerRadius: 16))

            if vm.isHost(store.uid) {
                Text("\(vm.answeredCount) of \(vm.players.count) answered").foregroundStyle(.secondary)
            }

            LiveAnswerGrid(options: vm.question?.options ?? [], selected: vm.myAnswer, correct: nil,
                           disabled: vm.isHost(store.uid) || vm.myAnswer != nil || vm.secondsLeft == 0) { i in
                Task { await vm.answer(i) }
            }

            if vm.myAnswer != nil { Text("Answer locked in. Waiting for others…").foregroundStyle(.secondary) }
            if vm.isHost(store.uid) {
                PrimaryButton(title: "Reveal Answer") { Task { await vm.control("reveal") } }
            }
        }
        .padding(Spacing.m)
        .frame(maxWidth: 900)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sensoryFeedback(.impact, trigger: vm.myAnswer)
    }

    // MARK: Reveal

    private func revealScreen(_ s: LiveSession) -> some View {
        let correct = s.revealedCorrectIndex
        let gotIt = vm.myAnswer != nil && vm.myAnswer == correct
        return ScrollView {
            VStack(spacing: Spacing.m) {
                if !vm.isHost(store.uid) {
                    Label(vm.myAnswer == nil ? "Time's up" : gotIt ? "Correct!" : "Incorrect",
                          systemImage: gotIt ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.title.bold())
                        .foregroundStyle(gotIt ? Color.novaSuccess : Color.novaDanger)
                }
                Text(vm.question?.prompt ?? "").font(.headline)
                LiveAnswerGrid(options: vm.question?.options ?? [], selected: vm.myAnswer, correct: correct, disabled: true) { _ in }

                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text("Top players").font(.headline)
                    ForEach(Array(vm.players.prefix(5).enumerated()), id: \.offset) { i, p in
                        HStack {
                            Text("\(i + 1)").font(.headline.monospacedDigit()).frame(width: 28)
                            Text(p.name).fontWeight(p.id == store.uid ? .bold : .regular)
                            Spacer()
                            Text("\(p.score)").monospacedDigit()
                        }
                    }
                }
                .padding(Spacing.m)
                .background(Color.novaCard, in: .rect(cornerRadius: 16))

                if vm.isHost(store.uid) {
                    let last = s.currentIndex + 1 >= s.questions.count
                    PrimaryButton(title: last ? "Show Final Results" : "Next Question") {
                        Task { await vm.control(last ? "end" : "next") }
                    }
                }
            }
            .padding(Spacing.m)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
    }
}

/// 2x2 answer tiles. Each has a colour AND a shape so players who can't
/// tell colours apart can still follow along when the host says "triangle".
struct LiveAnswerGrid: View {
    let options: [String]
    let selected: Int?
    let correct: Int?
    let disabled: Bool
    let onTap: (Int) -> Void
    private let shapes = ["triangle.fill", "diamond.fill", "circle.fill", "square.fill"]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: Spacing.m) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, option in
                Button { onTap(i) } label: {
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        HStack {
                            Image(systemName: shapes[i % 4])
                            Spacer()
                            if correct == i { Image(systemName: "checkmark.circle.fill") }
                            else if selected == i { Image(systemName: "hand.tap.fill") }
                        }
                        Text(option).font(.headline).multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .foregroundStyle(.white)
                    .padding(Spacing.m)
                    .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
                    .background(Color.answerColors[i % 4].gradient, in: .rect(cornerRadius: 16))
                    .opacity(opacity(for: i))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white, lineWidth: selected == i ? 4 : 0))
                }
                .buttonStyle(.plain)
                .disabled(disabled)
                .accessibilityLabel("\(["Triangle", "Diamond", "Circle", "Square"][i % 4]): \(option)")
                .accessibilityValue(correct == i ? "Correct answer" : selected == i ? "Your answer" : "")
            }
        }
    }

    private func opacity(for i: Int) -> Double {
        if let correct { return i == correct ? 1 : 0.35 }
        if let selected { return i == selected ? 1 : 0.5 }
        return 1
    }
}

/// Final results: podium for the top 3 and the ranked list.
struct LeaderboardView: View {
    let session: LiveSession
    let players: [LivePlayer]
    let myId: String?
    @State private var expanded = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                HStack(alignment: .bottom, spacing: Spacing.m) {
                    podium(rank: 2, height: 90)
                    podium(rank: 1, height: 130)
                    podium(rank: 3, height: 70)
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            Section {
                DisclosureGroup("Quiz details", isExpanded: $expanded) {
                    LabeledContent("Quiz", value: session.quizTitle)
                    LabeledContent("Creator", value: session.hostName)
                    LabeledContent("Participants", value: "\(players.count)")
                    LabeledContent("Sources", value: session.sourceNames.joined(separator: ", "))
                    LabeledContent("Date", value: session.createdAt.formatted(date: .abbreviated, time: .shortened))
                    LabeledContent("Duration", value: "\(session.questions.count * session.secondsPerQuestion / 60) min")
                    LabeledContent("Type", value: "Group")
                }
            }
            Section("Rankings") {
                ForEach(Array(players.enumerated()), id: \.offset) { i, p in
                    HStack(spacing: Spacing.m) {
                        Text("\(i + 1)").font(.headline.monospacedDigit()).frame(width: 28)
                        AvatarView(name: p.name, size: 32, color: p.isGuest ? .gray : .novaPrimary)
                        VStack(alignment: .leading) {
                            Text(p.name).fontWeight(p.id == myId ? .bold : .regular)
                            Text("\(p.correct)/\(session.questions.count) correct\(p.isGuest ? " · Guest" : "")")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(p.score)").font(.headline.monospacedDigit())
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Done") { dismiss() }.padding(Spacing.m).readableWidth()
        }
    }

    @ViewBuilder
    private func podium(rank: Int, height: CGFloat) -> some View {
        if players.count >= rank {
            let p = players[rank - 1]
            VStack(spacing: Spacing.xs) {
                AvatarView(name: p.name, size: 48, color: [Color.yellow, .gray, .brown][rank - 1])
                Text(p.name).font(.caption.weight(.semibold)).lineLimit(1)
                Text("\(p.score)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Text("\(rank)").font(.title.bold()).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: height)
                    .background([Color.yellow, .gray, .brown][rank - 1].gradient, in: .rect(cornerRadius: 12))
            }
            .frame(width: 96)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Place \(rank): \(p.name), \(p.score) points")
        }
    }
}
