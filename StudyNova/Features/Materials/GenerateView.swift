//
//  GenerateView.swift
//  StudyNova
//
//  Generate (design doc Feature 6, the advanced AI feature):
//    1. Tick the source files to use
//    2. Choose Summary, Flashcards or Quiz
//    3. Choose how many cards/questions and the difficulty
//    4. The server sends the files to Claude and saves the result
//    5. The new material opens automatically
//  Sprint 7 (AI generation)
//

import SwiftUI
internal import FirebaseFirestoreInternal
import FirebaseFirestore

@MainActor
@Observable
final class GenerateViewModel {
    var materials: [StudyMaterial] = []
    var selected: Set<String>
    var type: GeneratedType = .summary
    var difficulty: Difficulty = .medium
    var count = 10
    var title = ""
    var isGenerating = false
    var errorMessage: String?
    var result: GeneratedMaterial?

    init(preselected: Set<String>) { selected = preselected }

    var canGenerate: Bool { !selected.isEmpty && !isGenerating }

    func listen() async {
        do { for try await items in try MaterialService().materialsStream() { materials = items } }
        catch { errorMessage = error.localizedDescription }
    }

    func toggle(_ id: String) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }

    func generate() async {
        isGenerating = true
        defer { isGenerating = false }
        do {
            let id = try await AIService().generate(GenerateRequest(
                materialIds: Array(selected), type: type, difficulty: difficulty,
                count: count, title: title.trimmed.isEmpty ? nil : title.trimmed))
            result = try await FS.generated(try FS.uid).document(id).getDocument(as: GeneratedMaterial.self)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct GenerateView: View {
    @State private var vm: GenerateViewModel

    init(preselected: Set<String> = []) {
        _vm = State(initialValue: GenerateViewModel(preselected: preselected))
    }

    var body: some View {
        Form {
            Section {
                if vm.materials.isEmpty {
                    Text("Upload a file first to generate study material.").foregroundStyle(.secondary)
                }
                ForEach(vm.materials) { material in
                    let id = material.id ?? ""
                    Button { vm.toggle(id) } label: {
                        HStack(spacing: Spacing.m) {
                            Image(systemName: material.kind.icon).foregroundStyle(material.kind.color)
                            VStack(alignment: .leading) {
                                Text(material.name).foregroundStyle(.primary).lineLimit(1)
                                Text(material.sizeText).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: vm.selected.contains(id) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(vm.selected.contains(id) ? Color.novaPrimary : .secondary)
                                .font(.title3)
                        }
                    }
                    .accessibilityAddTraits(vm.selected.contains(id) ? .isSelected : [])
                }
            } header: {
                Text("Source Files")
            } footer: {
                Text("\(vm.selected.count) selected")
            }

            Section("Create") {
                Picker("Type", selection: $vm.type) {
                    ForEach(GeneratedType.allCases) { type in
                        Label(type.title, systemImage: type.icon).tag(type)
                    }
                }
                .pickerStyle(.segmented)

                if vm.type != .summary {
                    Stepper(value: $vm.count, in: 5...30, step: 5) {
                        LabeledContent(vm.type == .quiz ? "Questions" : "Cards", value: "\(vm.count)")
                    }
                }
                Picker("Difficulty", selection: $vm.difficulty) {
                    ForEach(Difficulty.allCases) { Text($0.title).tag($0) }
                }
                TextField("Title (optional)", text: $vm.title)
            }

            Section {
                Label("Your files are sent securely to the AI to create this material. Always double-check AI output against your lecture notes.",
                      systemImage: "info.circle")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Generate")
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: vm.isGenerating ? "Generating…" : "Generate \(vm.type.title)",
                          systemImage: "wand.and.stars", isLoading: vm.isGenerating) {
                Task { await vm.generate() }
            }
            .disabled(!vm.canGenerate)
            .padding(Spacing.m)
            .readableWidth()
        }
        .overlay {
            if vm.isGenerating {
                VStack(spacing: Spacing.m) {
                    NovaLogo(spin: 0).frame(width: 80).symbolEffect(.pulse)
                    Text("Reading your files and writing your \(vm.type.title.lowercased())…")
                        .font(.headline).multilineTextAlignment(.center)
                    Text("This can take up to a minute.").font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(Spacing.xl)
                .background(.regularMaterial, in: .rect(cornerRadius: 24))
                .accessibilityElement(children: .combine)
            }
        }
        .task { await vm.listen() }
        // The study screens arrive in Sprint 9; for now confirm it was saved.
        .alert("Created!", isPresented: Binding(get: { vm.result != nil }, set: { if !$0 { vm.result = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("\(vm.result?.title ?? "Your material") was saved to Generated Materials on Home.")
        }
        .errorAlert($vm.errorMessage)
    }
}
