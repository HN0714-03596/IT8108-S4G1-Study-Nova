//
//  BootAnimationView.swift
//  StudyNova
//
//  The boot-up animation shown on every cold launch:
//    1. the book outline fades in
//    2. the three orbits draw themselves while spinning
//    3. the nucleus pops in with a spring, the wordmark slides up
//    4. after a short hold the view calls `onFinished`
//  It respects the Reduce Motion accessibility setting (a simple fade
//  instead of spinning), and the user can tap to skip.
//  Sprint 2 (boot animation)
//

import SwiftUI

struct BootAnimationView: View {
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bookOpacity = 0.0
    @State private var orbitProgress: CGFloat = 0
    @State private var spin = -120.0
    @State private var nucleusScale: CGFloat = 0
    @State private var showWordmark = false
    @State private var finished = false

    var body: some View {
        ZStack {
            Color.novaBackground.ignoresSafeArea()

            VStack(spacing: Spacing.l) {
                NovaLogo(orbitProgress: orbitProgress, spin: spin,
                         nucleusScale: nucleusScale, bookOpacity: bookOpacity)
                    .frame(width: 180, height: 180)

                VStack(spacing: Spacing.xs) {
                    Text("Study Nova")
                        .font(.largeTitle.bold())
                        .foregroundStyle(Color.novaPrimary)
                    Text("Learn smarter, together")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .opacity(showWordmark ? 1 : 0)
                .offset(y: showWordmark ? 0 : 16)
            }
        }
        .contentShape(.rect)
        .onTapGesture { finish() }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Study Nova is starting")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Double tap to skip")
        .task { await play() }
    }

    private func play() async {
        if reduceMotion {
            // No movement: show the finished logo and fade the wordmark in.
            bookOpacity = 1; orbitProgress = 1; spin = 0; nucleusScale = 1
            withAnimation(.easeIn(duration: 0.4)) { showWordmark = true }
            try? await Task.sleep(for: .seconds(0.9))
            finish()
            return
        }

        withAnimation(.easeOut(duration: 0.4)) { bookOpacity = 1 }
        try? await Task.sleep(for: .seconds(0.2))

        withAnimation(.easeInOut(duration: 1.0)) {
            orbitProgress = 1
            spin = 0
        }
        try? await Task.sleep(for: .seconds(0.8))

        withAnimation(.spring(response: 0.45, dampingFraction: 0.5)) { nucleusScale = 1 }
        let impact = UIImpactFeedbackGenerator(style: .soft)
        impact.impactOccurred()

        withAnimation(.easeOut(duration: 0.5).delay(0.1)) { showWordmark = true }
        try? await Task.sleep(for: .seconds(1.0))
        finish()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onFinished()
    }
}

#Preview { BootAnimationView {} }
