//
//  ForgotPasswordView.swift
//  StudyNova
//
//  Forgot password (design doc Feature 3), 3 steps:
//    1. Enter the account email - "Email not found" if no account
//    2. Enter the 6-digit code from the email - "Invalid code" if wrong
//    3. Set a new password, then return to Log In
//  The code is created, emailed, checked and rate-limited by Cloud
//  Functions (functions/src/auth.ts).
//  Sprint 4 (log in / forgot password)
//

import SwiftUI

@MainActor
@Observable
final class ForgotPasswordViewModel {
    enum Step { case email, code, newPassword, done }

    var step: Step = .email
    var email = ""
    //temp test line
//    var step: Step = .code
//    var email = "test@gmail.com"
    //
    var code = ""
    var newPassword = ""
    var confirmPassword = ""
    var isLoading = false
    var fieldError: String?

    private var resetToken = ""
    private let auth: AuthServicing
    init(auth: AuthServicing = AuthService()) { self.auth = auth }

    var canContinue: Bool {
        switch step {
        case .email: Validators.isValidEmail(email)
        case .code: Validators.isSixDigitCode(code)
        case .newPassword: !newPassword.isEmpty && newPassword == confirmPassword
        case .done: true
        }
    }

    func next() async {
        fieldError = nil
        isLoading = true
        defer { isLoading = false }
        do {
            switch step {
            case .email:
                try await auth.sendCode(email: email, purpose: .reset)
                step = .code
            case .code:
                resetToken = try await auth.verifyCode(email: email, code: code, purpose: .reset)
                step = .newPassword
            case .newPassword:
                if let problem = Validators.passwordProblem(newPassword) { fieldError = problem; return }
                try await auth.resetPassword(email: email, token: resetToken, newPassword: newPassword)
                step = .done
            case .done: break
            }
        } catch {
            if step == .code { code = "" }
            fieldError = error.localizedDescription
        }
    }
}

struct ForgotPasswordView: View {
    @State private var vm = ForgotPasswordViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                Image(systemName: icon)
                    .font(.system(size: 44))
                    .foregroundStyle(Color.novaPrimary)
                    .frame(width: 88, height: 88)
                    .background(Color.novaPrimary.opacity(0.12), in: .rect(cornerRadius: 22))
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)

                switch vm.step {
                case .email:
                    header("Reset Password", "Enter the email linked to your account and we'll send you a verification code.")
                    NovaTextField(label: "Email", text: $vm.email, prompt: "name@student.polytechnic.bh",
                                  keyboard: .emailAddress, contentType: .emailAddress, error: vm.fieldError)
                case .code:
                    header("Enter code", "We sent a 6-digit code to \(vm.email). It expires in 10 minutes.")
                    CodeEntryField(code: $vm.code, isError: vm.fieldError != nil).frame(maxWidth: .infinity)
                    //temp test line
//                    TextField("123456", text: $vm.code)
//                        .keyboardType(.numberPad)
//                        .padding()
//                        .background(Color.novaCard, in: .rect(cornerRadius: 12))
                    //
                    if let error = vm.fieldError {
                        Text(error).font(.footnote).foregroundStyle(Color.novaDanger)
                    }
                case .newPassword:
                    header("New password", "Choose a new password for your account.")
                    NovaTextField(label: "New password", text: $vm.newPassword, isSecure: true,
                                  contentType: .newPassword, error: vm.fieldError)
                    NovaTextField(label: "Confirm password", text: $vm.confirmPassword, isSecure: true, contentType: .newPassword,
                                  error: !vm.confirmPassword.isEmpty && vm.confirmPassword != vm.newPassword ? "Passwords don't match." : nil)
                case .done:
                    header("Password updated", "You can now log in with your new password.")
                }

                PrimaryButton(title: buttonTitle, isLoading: vm.isLoading) {
                    if vm.step == .done { dismiss() } else { Task { await vm.next() } }
                }
                .disabled(!vm.canContinue)
            }
            .padding(Spacing.l)
            .readableWidth()
            .animation(.snappy, value: vm.step)
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private var icon: String {
        switch vm.step {
        case .email: "lock.fill"
        case .code: "envelope.badge.fill"
        case .newPassword: "key.fill"
        case .done: "checkmark.seal.fill"
        }
    }

    private var buttonTitle: String {
        switch vm.step {
        case .email: "Send Code"
        case .code: "Verify"
        case .newPassword: "Save Password"
        case .done: "Back to Log In"
        }
    }

    private func header(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(title).font(.largeTitle.bold())
            Text(subtitle).foregroundStyle(.secondary)
        }
    }
}
