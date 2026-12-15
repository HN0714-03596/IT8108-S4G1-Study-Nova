//
//  FlashcardsView.swift
//  StudyNova
//
//  Flashcard study mode: tap to flip (3D rotation), swipe right for
//  "Got it", left for "Still learning". Known cards are saved to
//  Firestore so progress is kept between sessions. Buttons do the same
//  as the swipes so VoiceOver and Switch Control users can study too.
//  Sprint 8 (notes + flashcards)
//

import SwiftUI

@MainActor
@Observable
final class FlashcardsViewModel {
    let item: GeneratedMaterial
    private(set) var deck: [Flashcard]
    var index = 0
    var showBack = false
    var known: Set<String>
    var onlyUnknown = false

    init(item: GeneratedMaterial) {
        self.item = item
        self.deck = item.flashcards ?? []
        self.known = Set(item.knownCardIds ?? [])
    }

    var current: Flashcard? { index < deck.count ? deck[index] : nil }
    var progressText: String { "\(min(index + 1, deck.count)) / \(deck.count)" }
    var isFinished: Bool { index >= deck.count }

    func mark(known isKnown: Bool) {
        guard let card = current else { return }
        if isKnown { known.insert(card.id) } else { known.remove(card.id) }
        showBack = false
        index += 1
        Task { try? await MaterialService().setKnownCards(Array(known), for: item) }
    }

    func restart(onlyUnknown: Bool) {
        let all = item.flashcards ?? []
        deck = onlyUnknown ? all.filter { !known.contains($0.id) } : all.shuffled()
        index = 0
        showBack = false
    }
}

struct FlashcardsView: View {
    @State private var vm: FlashcardsViewModel
    @State private var drag: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(item: GeneratedMaterial) { _vm = State(initialValue: FlashcardsViewModel(item: item)) }

    var body: some View {
        VStack(spacing: Spacing.l) {
            if let card = vm.current {
                ProgressView(value: Double(vm.index), total: Double(max(vm.deck.count, 1)))
                Text(vm.progressText).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)

                cardView(card)
                    .offset(x: drag.width)
                    .rotationEffect(.degrees(Double(drag.width) / 20))
                    .gesture(
                        DragGesture()
                            .onChanged { drag = $0.translation }
                            .onEnded { value in
                                if abs(value.translation.width) > 120 {
                                    vm.mark(known: value.translation.width > 0)
                                }
                                withAnimation(.spring) { drag = .zero }
                            }
                    )
                    .onTapGesture { flip() }
                    .accessibilityElement()
                    .accessibilityLabel(vm.showBack ? "Answer: \(card.back)" : "Question: \(card.front)")
                    .accessibilityHint("Double tap to flip")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { flip() }

                HStack(spacing: Spacing.m) {
                    Button { vm.mark(known: false) } label: {
                        Label("Still learning", systemImage: "arrow.uturn.backward")
                            .frame(maxWidth: .infinity, minHeight: Spacing.minTap)
                    }
                    .buttonStyle(.bordered).tint(.orange)
                    Button { vm.mark(known: true) } label: {
                        Label("Got it", systemImage: "checkmark")
                            .frame(maxWidth: .infinity, minHeight: Spacing.minTap)
                    }
                    .buttonStyle(.borderedProminent).tint(.green)
                }
            } else {
                finished
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.novaBackground)
        .navigationTitle(vm.item.title)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: vm.index)
    }

    private func flip() {
        if reduceMotion { vm.showBack.toggle() }
        else { withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { vm.showBack.toggle() } }
    }

    private func cardView(_ card: Flashcard) -> some View {
        ZStack {
            face(text: card.front, label: "QUESTION", color: .typeFlashcards)
                .opacity(vm.showBack ? 0 : 1)
            face(text: card.back, label: "ANSWER", color: .novaAccent)
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .opacity(vm.showBack ? 1 : 0)
        }
        .rotation3DEffect(.degrees(vm.showBack && !reduceMotion ? 180 : 0), axis: (x: 0, y: 1, z: 0))
        .frame(maxWidth: .infinity, minHeight: 320)
    }

    private func face(text: String, label: String, color: Color) -> some View {
        VStack(spacing: Spacing.m) {
            Text(label).font(.caption.weight(.bold)).foregroundStyle(color)
            Text(text).font(.title2.weight(.semibold)).multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            Text("Tap to flip").font(.caption).foregroundStyle(.tertiary)
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.novaCard, in: .rect(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(color.opacity(0.4), lineWidth: 2))
        .shadow(color: .black.opacity(0.08), radius: 12, y: 6)
    }

    private var finished: some View {
        let total = vm.item.flashcards?.count ?? 0
        return ContentUnavailableView {
            Label("Deck complete", systemImage: "checkmark.seal.fill")
        } description: {
            Text("You know \(vm.known.count) of \(total) cards.")
        } actions: {
            if vm.known.count < total {
                Button("Review \(total - vm.known.count) still learning") { vm.restart(onlyUnknown: true) }
                    .buttonStyle(.borderedProminent)
            }
            Button("Shuffle and restart") { vm.restart(onlyUnknown: false) }
        }
    }
}
