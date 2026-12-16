//
//  ChatListView.swift
//  StudyNova
//
//  "Chats" history (design doc Feature 11 optional steps): search,
//  reopen, rename and delete past conversations, or start a new one.
//  On iPad this becomes a two-column split view (list + conversation).
//  Sprint 9 (AI chat)
//

import SwiftUI

@MainActor
@Observable
final class ChatListViewModel {
    var chats: [ChatThread] = []
    var search = ""
    var errorMessage: String?

    var filtered: [ChatThread] {
        search.isEmpty ? chats : chats.filter {
            $0.title.localizedCaseInsensitiveContains(search) || $0.lastMessage.localizedCaseInsensitiveContains(search)
        }
    }

    /// Groups chats into Today / Previous 7 Days / Older like the design.
    var sections: [(String, [ChatThread])] {
        let cal = Calendar.current
        let weekAgo = cal.date(byAdding: .day, value: -7, to: Date())!
        let today = filtered.filter { cal.isDateInToday($0.updatedAt) }
        let week = filtered.filter { !cal.isDateInToday($0.updatedAt) && $0.updatedAt > weekAgo }
        let older = filtered.filter { $0.updatedAt <= weekAgo }
        return [("Today", today), ("Previous 7 Days", week), ("Older", older)].filter { !$0.1.isEmpty }
    }

    func listen() async {
        do { for try await items in try ProfileService().chatsStream() { chats = items } }
        catch { errorMessage = error.localizedDescription }
    }

    func delete(_ chat: ChatThread) async {
        guard let id = chat.id else { return }
        do { try await ProfileService().deleteChat(id) } catch { errorMessage = error.localizedDescription }
    }

    func rename(_ chat: ChatThread, to title: String) async {
        guard let id = chat.id, !title.trimmed.isEmpty else { return }
        do { try await ProfileService().renameChat(id, to: title.trimmed) } catch { errorMessage = error.localizedDescription }
    }
}

/// Which conversation is open: an existing one or a fresh one.
enum ChatSelection: Hashable { case new(UUID), existing(String) }

struct ChatListView: View {
    @State private var vm = ChatListViewModel()
    @State private var selection: ChatSelection?
    @State private var renaming: ChatThread?
    @State private var newTitle = ""

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(vm.sections, id: \.0) { title, chats in
                    Section(title) {
                        ForEach(chats) { chat in
                            NavigationLink(value: ChatSelection.existing(chat.id ?? "")) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(chat.title).font(.headline).lineLimit(1)
                                    Text(chat.lastMessage).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }
                            .swipeActions {
                                Button("Delete", systemImage: "trash", role: .destructive) { Task { await vm.delete(chat) } }
                                Button("Rename", systemImage: "pencil") { newTitle = chat.title; renaming = chat }
                                    .tint(.orange)
                            }
                            .contextMenu {
                                Button("Rename", systemImage: "pencil") { newTitle = chat.title; renaming = chat }
                                Button("Delete", systemImage: "trash", role: .destructive) { Task { await vm.delete(chat) } }
                            }
                        }
                    }
                }
            }
            .searchable(text: $vm.search, prompt: "Search chats")
            .navigationTitle("Chats")
            .toolbar {
                Button("New Chat", systemImage: "square.and.pencil") { selection = .new(UUID()) }
            }
            .overlay {
                if vm.chats.isEmpty {
                    ContentUnavailableView {
                        Label("No chats yet", systemImage: "sparkles")
                    } description: {
                        Text("Ask Study Nova AI anything about your course materials.")
                    } actions: {
                        Button("Start a chat") { selection = .new(UUID()) }.buttonStyle(.borderedProminent)
                    }
                }
            }
        } detail: {
            switch selection {
            case .existing(let id): ChatView(chatId: id).id(id)
            case .new(let token): ChatView(chatId: nil).id(token)
            case nil: ContentUnavailableView("Select a chat", systemImage: "bubble.left.and.bubble.right")
            }
        }
        .task { await vm.listen() }
        .alert("Rename chat", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Title", text: $newTitle)
            Button("Save") { if let chat = renaming { Task { await vm.rename(chat, to: newTitle) } } }
            Button("Cancel", role: .cancel) {}
        }
        .errorAlert($vm.errorMessage)
    }
}
