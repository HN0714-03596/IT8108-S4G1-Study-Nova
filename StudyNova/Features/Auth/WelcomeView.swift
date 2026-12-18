//
//  WelcomeView.swift
//  StudyNova
//
//  First screen after the boot animation: logo, tagline, "Create Account",
//  "Log In", and "Join a quiz as guest" (Guest role).
//  Sprint 2 (welcome), Sprint 14 (guest entry)
//

import SwiftUI

enum AuthRoute: Hashable {
    case register, login, forgotPassword, guestJoin
}

struct WelcomeView: View {
    @State private var path: [AuthRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: Spacing.l) {
                Spacer()
                NovaLogo().frame(width: 150, height: 150)
                VStack(spacing: Spacing.s) {
                    Text("Study Nova")
                        .font(.largeTitle.bold())
                        .foregroundStyle(Color.novaPrimary)
                    Text("Turn your course files into summaries, flashcards and quizzes, then study together.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                Spacer()
                VStack(spacing: Spacing.m) {
                    PrimaryButton(title: "Create Account") { path.append(.register) }
                    SecondaryButton(title: "Log In") { path.append(.login) }
                    Button("Join a live quiz as a guest") { path.append(.guestJoin) }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: Spacing.minTap)
                }
                Text("By continuing you agree to the Terms of Service and Privacy Policy.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(Spacing.l)
            .readableWidth()
            .navigationDestination(for: AuthRoute.self) { route in
                switch route {
                case .register: RegisterFlowView()
                case .login: LoginView(path: $path)
                case .forgotPassword: ForgotPasswordView()
                case .guestJoin: GuestJoinView()
                }
            }
        }
    }
}

#Preview { WelcomeView().environment(SessionStore()) }
