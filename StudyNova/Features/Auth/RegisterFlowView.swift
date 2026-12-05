//
//  RegisterFlowView.swift
//  StudyNova
//
//  Registration in 4 steps, as in the design document:
//    1. Enter email -> Continue (a 6-digit code is emailed)
//    2. Enter the code (or "Send again")
//    3. About you: name and phone
//    4. Create + confirm password -> account is created -> Home
//  Sprint 3 (registration + roles)
//

import SwiftUI

@MainActor
@Observable
final class RegisterViewModel {
    enum Step: Int, CaseIterable { case email, code, about, password }

    var step: Step = .email
    var email = ""
    var code = ""
    var name = ""
    var phone = ""
    var password = ""
    var confirmPassword = ""
    var isLoading = false
    var errorMessage: String?
    var fieldError: String?
    var resendCountdown = 0
    /// Sprint 3 has no session routing yet, so the flow shows its own
    /// confirmation. From Sprint 4 SessionStore opens the app instead.
    var registered = false

    private var verificationToken = ""
    private let auth: AuthServicing

    init(auth: AuthServicing = AuthService()) { self.auth = auth }

    var detectedRole: UserRole { UserRole.from(email: email) }

    var canContinue: Bool {
        switch step {
        case .email: Validators.isValidEmail(email)
        case .code: Validators.isSixDigitCode(code)
        case .about: Validators.isValidName(name) && Validators.isValidPhone(phone)
        case .password: !password.isEmpty && password == confirmPassword
        }
    }

    func next() async {
        fieldError = nil
        isLoading = true
        defer { isLoading = false }
        do {
            switch step {
            case .email:
                try await auth.sendCode(email: email, purpose: .register)
                startCountdown()
                step = .code
            case .code:
                verificationToken = try await auth.verifyCode(email: email, code: code, purpose: .register)
                step = .about
            case .about:
                step = .password
            case .password:
                if let problem = Validators.passwordProblem(password) {
                    fieldError = problem
                    return
                }
                try await auth.register(email: email, password: password, name: name, phone: phone, token: verificationToken)
                registered = true
            }
        } catch {
            if step == .code { code = "" ; fieldError = error.localizedDescription }
            else { errorMessage = error.localizedDescription }
        }
    }

    func back() {
        fieldError = nil
        if let previous = Step(rawValue: step.rawValue - 1) { step = previous }
    }

    func resend() async {
        guard resendCountdown == 0 else { return }
        do {
            try await auth.sendCode(email: email, purpose: .register)
            startCountdown()
        } catch { errorMessage = error.localizedDescription }
    }

    private func startCountdown() {
        resendCountdown = 30
        Task {
            while resendCountdown > 0 {
                try? await Task.sleep(for: .seconds(1))
                resendCountdown -= 1
            }
        }
    }
}

struct RegisterFlowView: View {
    @State private var vm = RegisterViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if vm.registered {
            ContentUnavailableView {
                Label("Account created", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(Color.novaSuccess)
            } description: {
                Text("Welcome to Study Nova, \(vm.name). You joined as \(vm.detectedRole.title).")
            } actions: {
                Button("Done") { dismiss() }.buttonStyle(.glassProminent)
            }
            .navigationBarBackButtonHidden()
        } else {
            form
        }
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                ProgressView(value: Double(vm.step.rawValue + 1), total: Double(RegisterViewModel.Step.allCases.count))
                    .accessibilityLabel("Step \(vm.step.rawValue + 1) of 4")

                switch vm.step {
                case .email: emailStep
                case .code: codeStep
                case .about: aboutStep
                case .password: passwordStep
                }

                PrimaryButton(title: vm.step == .password ? "Create Account" : "Continue",
                              isLoading: vm.isLoading) {
                    Task { await vm.next() }
                }
                .disabled(!vm.canContinue)
            }
            .padding(Spacing.l)
            .readableWidth()
            .animation(.snappy, value: vm.step)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Step \(vm.step.rawValue + 1) of 4")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(vm.step != .email)
        .toolbar {
            if vm.step != .email {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Back", systemImage: "chevron.backward") { vm.back() }
                }
            }
        }
        .errorAlert($vm.errorMessage)
    }

    private var emailStep: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("Create Account").font(.largeTitle.bold())
            Text("Use your university email. Faculty accounts are detected automatically from the email address.")
                .foregroundStyle(.secondary)
            NovaTextField(label: "Email", text: $vm.email, prompt: "name@student.polytechnic.bh",
                          keyboard: .emailAddress, contentType: .emailAddress)
            if Validators.isValidEmail(vm.email) {
                HStack { Text("You'll join as"); RoleBadge(role: vm.detectedRole) }
                    .font(.footnote)
            }
        }
    }

    private var codeStep: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("Check your email").font(.largeTitle.bold())
            Text("Enter the 6-digit code we sent to \(vm.email).").foregroundStyle(.secondary)
            CodeEntryField(code: $vm.code, isError: vm.fieldError != nil)
                .frame(maxWidth: .infinity)
            if let error = vm.fieldError {
                Text(error).font(.footnote).foregroundStyle(Color.novaDanger)
            }
            Button(vm.resendCountdown > 0 ? "Send again in \(vm.resendCountdown)s" : "Didn't get a code? Send again") {
                Task { await vm.resend() }
            }
            .disabled(vm.resendCountdown > 0)
            .font(.subheadline)
        }
    }

    private var aboutStep: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("About you").font(.largeTitle.bold())
            Text("Tell us your name and phone number.").foregroundStyle(.secondary)
            NovaTextField(label: "Full name", text: $vm.name, prompt: "Habib Naser", contentType: .name)
            NovaTextField(label: "Phone", text: $vm.phone, prompt: "+973 3312 4567",
                          keyboard: .phonePad, contentType: .telephoneNumber,
                          error: vm.phone.isEmpty || Validators.isValidPhone(vm.phone) ? nil : "Enter an 8-digit Bahrain number.")
        }
    }

    private var passwordStep: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("Create a password").font(.largeTitle.bold())
            NovaTextField(label: "Password", text: $vm.password, isSecure: true, contentType: .newPassword,
                          error: vm.fieldError)
            NovaTextField(label: "Confirm password", text: $vm.confirmPassword, isSecure: true, contentType: .newPassword,
                          error: !vm.confirmPassword.isEmpty && vm.confirmPassword != vm.password ? "Passwords don't match." : nil)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                requirement("At least 8 characters", vm.password.count >= 8)
                requirement("Contains a letter", vm.password.rangeOfCharacter(from: .letters) != nil)
                requirement("Contains a number", vm.password.rangeOfCharacter(from: .decimalDigits) != nil)
            }
            .font(.footnote)
        }
    }

    private func requirement(_ text: String, _ met: Bool) -> some View {
        Label(text, systemImage: met ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(met ? Color.novaSuccess : .secondary)
            .accessibilityValue(met ? "met" : "not met")
    }
}
