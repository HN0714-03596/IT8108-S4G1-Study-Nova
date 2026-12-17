//
//  GeneratedMaterialView.swift
//  StudyNova
//
//  Opens a generated item with the right screen:
//    summary    -> SummaryView (notes with Key ideas sections)
//    flashcards -> FlashcardsView
//    quiz       -> QuizSetupView
//  Also lists all generated items.
//  Sprint 9 (notes + flashcards), Sprint 13 (quiz setup)
//

import SwiftUI

struct GeneratedMaterialView: View {
    let item: GeneratedMaterial
    var body: some View {
        switch item.type {
        case .summary: SummaryView(item: item)
        case .flashcards: FlashcardsView(item: item)
        case .quiz: QuizQuestionsPreview(item: item)
        }
    }
}

struct SummaryView: View {
    let item: GeneratedMaterial
    @State private var showShare = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Label("Summary", systemImage: "text.book.closed.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(Color.typeSummary)
                    Text(item.title).font(.largeTitle.bold())
                    Text("From \(item.sourceNames.joined(separator: ", ")) · \(item.createdAt.formatted(date: .abbreviated, time: .omitted))")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(item.summary ?? [], id: \.self) { section in
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        Text(section.heading).font(.title3.bold())
                        // Markdown so the AI can use **bold** and bullet points.
                        Text(LocalizedStringKey(section.body))
                            .font(.body)
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(Spacing.l)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ShareLink(item: plainText, subject: Text(item.title))
        }
    }

    private var plainText: String {
        ([item.title] + (item.summary ?? []).map { "\n\($0.heading)\n\($0.body)" }).joined(separator: "\n")
    }
}

struct GeneratedListView: View {
    let items: [GeneratedMaterial]
    @State private var filter: GeneratedType?

    private var filtered: [GeneratedMaterial] {
        guard let filter else { return items }
        return items.filter { $0.type == filter }
    }

    var body: some View {
        List(filtered) { item in
            NavigationLink(value: HomeRoute.generated(item)) {
                Label {
                    VStack(alignment: .leading) {
                        Text(item.title)
                        Text("\(item.type.title) · \(item.createdAt.formatted(.relative(presentation: .named)))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: item.type.icon).foregroundStyle(item.type.color)
                }
            }
            .swipeActions {
                Button("Delete", systemImage: "trash", role: .destructive) {
                    Task { try? await MaterialService().deleteGenerated(item) }
                }
            }
        }
        .navigationTitle("Generated Materials")
        .toolbar {
            Menu("Filter", systemImage: "line.3.horizontal.decrease.circle") {
                Picker("Type", selection: $filter) {
                    Text("All").tag(GeneratedType?.none)
                    ForEach(GeneratedType.allCases) { Text($0.title).tag(GeneratedType?.some($0)) }
                }
            }
        }
        .overlay {
            if filtered.isEmpty { ContentUnavailableView("Nothing here yet", systemImage: "sparkles") }
        }
    }
}

/// Sprint 9-12: quizzes can be generated but not taken yet, so this lists
/// the questions with the correct answer. Replaced by QuizSetupView in Sprint 13.
struct QuizQuestionsPreview: View {
    let item: GeneratedMaterial
    var body: some View {
        List {
            ForEach(Array((item.questions ?? []).enumerated()), id: \.offset) { index, q in
                Section("Question \(index + 1)") {
                    Text(q.prompt).font(.headline)
                    ForEach(Array(q.options.enumerated()), id: \.offset) { i, option in
                        Label(option, systemImage: i == q.correctIndex ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(i == q.correctIndex ? Color.novaSuccess : .primary)
                    }
                    if !q.explanation.isEmpty {
                        Text(q.explanation).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(item.title)
    }
}
