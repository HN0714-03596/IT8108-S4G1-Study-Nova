//
//  LoginView.swift
//  StudyNova
//
//  "Welcome back" log in screen (design doc Feature 2):
//  email + password, Log In, "Forgot Password?", "Create one".
//  An invalid email or password shows an error under the form.
//  Sprint 4 (log in + sessions)
//

import SwiftUI

@MainActor
@Observable
final class LoginViewModel {
    var email = ""
    var password = ""
    var isLoading = false
    var errorMessage: String?

    private let auth: AuthServicing
    init(auth: AuthServicing = AuthService()) { self.auth = auth }

    var canSubmit: Bool { Validators.isValidEmail(email) && !password.isEmpty && !isLoading }

    func logIn() async {
        guard canSubmit else { return }
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }
        do {
            try await auth.signIn(email: email, password: password)
            // SessionStore's auth listener moves the app to Home.
        } catch {
            errorMessage = error.localizedDescription
            password = ""
        }
    }
}

struct LoginView: View {
    @Binding var path: [AuthRoute]
    @State private var vm = LoginViewModel()
    @FocusState private var focus: Field?
    enum Field { case email, password }

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.l) {
                NovaLogo().frame(width: 90, height: 90)
                VStack(spacing: Spacing.xs) {
                    Text("Welcome back").font(.largeTitle.bold())
                    Text("Log in to continue studying").foregroundStyle(.secondary)
                }

                VStack(spacing: Spacing.m) {
                    NovaTextField(label: "Email", text: $vm.email, prompt: "name@student.polytechnic.bh",
                                  keyboard: .emailAddress, contentType: .username)
                        .focused($focus, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focus = .password }
                    NovaTextField(label: "Password", text: $vm.password, isSecure: true, contentType: .password)
                        .focused($focus, equals: .password)
                        .submitLabel(.go)
                        .onSubmit { Task { await vm.logIn() } }

                    HStack {
                        Spacer()
                        Button("Forgot Password?") { path.append(.forgotPassword) }
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: Spacing.minTap)
                    }
                }

                if let error = vm.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(Color.novaDanger)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Spacing.m)
                        .background(Color.novaDanger.opacity(0.1), in: .rect(cornerRadius: 12))
                        .accessibilityAddTraits(.updatesFrequently)
                }

                PrimaryButton(title: "Log In", isLoading: vm.isLoading) {
                    Task { await vm.logIn() }
                }
                .disabled(!vm.canSubmit)

                HStack(spacing: Spacing.xs) {
                    Text("Don't have an account?").foregroundStyle(.secondary)
                    Button("Create one") { path.append(.register) }.fontWeight(.semibold)
                }
                .font(.subheadline)
            }
            .padding(Spacing.l)
            .readableWidth()
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { focus = .email }
    }
}
