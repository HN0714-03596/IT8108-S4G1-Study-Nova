//
//  ChatView.swift
//  StudyNova
//
//  "Study Nova AI" conversation (design doc Feature 11). The user can
//  attach their uploaded materials as context ("Using: Week 3 notes"),
//  and the assistant answers from those files first. Messages are stored
//  in Firestore by the Cloud Function so history survives reinstalling.
//  Suggested follow-ups ("Make me 5 flashcards on this") are offered.
//  Sprint 9 (AI chat)
//

import SwiftUI

@MainActor
@Observable
final class ChatViewModel {
    var chatId: String?
    var messages: [ChatMessage] = []
    var draft = ""
    var isSending = false
    var errorMessage: String?
    var materials: [StudyMaterial] = []
    var attached: Set<String> = []
    /// Shown immediately while waiting for the server copy.
    var pendingUserText: String?

    init(chatId: String?) { self.chatId = chatId }

    func listen() async {
        async let materialsTask: Void = listenMaterials()
        await listenMessages()
        await materialsTask
    }

    func listenMessages() async {
        guard let chatId else { return }
        do { for try await items in try ProfileService().messagesStream(chatId: chatId) { messages = items; pendingUserText = nil } }
        catch { errorMessage = error.localizedDescription }
    }

    private func listenMaterials() async {
        do { for try await items in try MaterialService().materialsStream() { materials = items } } catch {}
    }

    func send(_ text: String? = nil) async {
        let message = (text ?? draft).trimmed
        guard !message.isEmpty, !isSending else { return }
        draft = ""
        pendingUserText = message
        isSending = true
        defer { isSending = false }
        do {
            let response = try await AIService().chat(ChatRequest(chatId: chatId, message: message, materialIds: Array(attached)))
            if chatId == nil {
                // First message created the chat: start listening to it.
                chatId = response.chatId
                messages = [
                    ChatMessage(role: .user, text: message, createdAt: Date()),
                    ChatMessage(role: .assistant, text: response.reply, createdAt: Date()),
                ]
                pendingUserText = nil
                Task { await listenMessages() }
            }
        } catch {
            pendingUserText = nil
            draft = message
            errorMessage = error.localizedDescription
        }
    }
}

struct ChatView: View {
    @State private var vm: ChatViewModel
    @State private var showAttach = false
    @FocusState private var inputFocused: Bool

    init(chatId: String?) { _vm = State(initialValue: ChatViewModel(chatId: chatId)) }

    private let suggestions = [
        "Explain this topic like I'm new to it",
        "Make me 5 flashcards on this",
        "Quiz me with 3 questions",
    ]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.m) {
                    if vm.messages.isEmpty && vm.pendingUserText == nil {
                        intro
                    }
                    // Indexed because the two local messages shown before the
                    // server copy arrives have no Firestore id yet.
                    ForEach(Array(vm.messages.enumerated()), id: \.offset) { _, message in
                        MessageBubble(role: message.role, text: message.text)
                    }
                    if let pending = vm.pendingUserText {
                        MessageBubble(role: .user, text: pending)
                    }
                    if vm.isSending {
                        TypingIndicator().id("typing")
                    }
                    if let last = vm.messages.last, last.role == .assistant, !vm.isSending {
                        suggestionChips
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(Spacing.m)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: vm.messages.count) { withAnimation { proxy.scrollTo("bottom") } }
            .onChange(of: vm.isSending) { withAnimation { proxy.scrollTo("bottom") } }
        }
        .safeAreaInset(edge: .bottom) { inputBar }
        .navigationTitle("Study Nova AI")
        .navigationBarTitleDisplayMode(.inline)
        .task { await vm.listen() }
        .sheet(isPresented: $showAttach) { attachSheet }
        .errorAlert($vm.errorMessage)
    }

    private var intro: some View {
        VStack(spacing: Spacing.m) {
            NovaLogo().frame(width: 70, height: 70)
            Text("Hi! I'm Study Nova AI").font(.title2.bold())
            Text("Ask me about anything you're studying. Attach your materials with the paperclip and I'll answer from them.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            ForEach(suggestions, id: \.self) { suggestion in
                Button(suggestion) { Task { await vm.send(suggestion) } }
                    .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xl)
    }

    private var suggestionChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(suggestions, id: \.self) { s in
                    Button(s) { Task { await vm.send(s) } }
                        .buttonStyle(.bordered).controlSize(.small)
                }
            }
        }
    }

    private var inputBar: some View {
        VStack(spacing: Spacing.xs) {
            if !vm.attached.isEmpty {
                let names = vm.materials.filter { vm.attached.contains($0.id ?? "") }.map(\.name)
                Label("Using: \(names.joined(separator: ", "))", systemImage: "paperclip")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(alignment: .bottom, spacing: Spacing.s) {
                Button { showAttach = true } label: {
                    Image(systemName: "paperclip").font(.title3)
                        .frame(width: Spacing.minTap, height: Spacing.minTap)
                }
                .accessibilityLabel("Attach study materials")

                TextField("Ask about your materials…", text: $vm.draft, axis: .vertical)
                    .lineLimit(1...5)
                    .focused($inputFocused)
                    .padding(.horizontal, Spacing.m)
                    .padding(.vertical, 10)
                    .background(Color.novaCard, in: .rect(cornerRadius: 20))
                    .onSubmit { Task { await vm.send() } }

                Button { Task { await vm.send() } } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 34))
                }
                .disabled(vm.draft.trimmed.isEmpty || vm.isSending)
                .accessibilityLabel("Send")
            }
        }
        .padding(Spacing.s)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
        .padding(.horizontal, Spacing.s)
        .padding(.bottom, Spacing.xs)
        .frame(maxWidth: 760)
    }

    private var attachSheet: some View {
        NavigationStack {
            List(vm.materials) { material in
                let id = material.id ?? ""
                Button {
                    if vm.attached.contains(id) { vm.attached.remove(id) } else { vm.attached.insert(id) }
                } label: {
                    HStack {
                        Label(material.name, systemImage: material.kind.icon).foregroundStyle(.primary)
                        Spacer()
                        if vm.attached.contains(id) { Image(systemName: "checkmark").foregroundStyle(Color.novaPrimary) }
                    }
                }
            }
            .overlay { if vm.materials.isEmpty { ContentUnavailableView("No uploaded files", systemImage: "tray") } }
            .navigationTitle("Use materials")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { showAttach = false } }
        }
        .presentationDetents([.medium, .large])
    }
}

struct MessageBubble: View {
    let role: ChatMessage.Role
    let text: String

    var body: some View {
        HStack(alignment: .top) {
            if role == .user { Spacer(minLength: 48) }
            if role == .assistant {
                Image(systemName: "sparkles").foregroundStyle(Color.novaAccent)
                    .frame(width: 28, height: 28)
                    .background(Color.novaAccent.opacity(0.12), in: .circle)
                    .accessibilityHidden(true)
            }
            Text(LocalizedStringKey(text))
                .textSelection(.enabled)
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, 10)
                .foregroundStyle(role == .user ? .white : .primary)
                .background(role == .user ? AnyShapeStyle(Color.novaPrimary) : AnyShapeStyle(Color.novaCard),
                            in: .rect(cornerRadius: 18))
            if role == .assistant { Spacer(minLength: 24) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(role == .user ? "You said: \(text)" : "Study Nova AI said: \(text)")
    }
}

struct TypingIndicator: View {
    @State private var phase = 0.0
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3) { i in
                Circle().fill(.secondary).frame(width: 8, height: 8)
                    .opacity(0.3 + 0.7 * abs(sin(phase + Double(i) * 0.6)))
            }
        }
        .padding(Spacing.m)
        .background(Color.novaCard, in: .capsule)
        .onAppear { withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) { phase = .pi } }
        .accessibilityLabel("Study Nova AI is typing")
    }
}
