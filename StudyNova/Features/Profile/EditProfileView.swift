//
//  EditProfileView.swift
//  StudyNova
//
//  Edit Profile (design doc Feature 7): name, phone and email are shown,
//  password is masked. After "Save", a PIN is emailed and a pop-up asks
//  for it ("Confirm Changes") before anything is changed. Password changes
//  need the current password. Also Send Feedback and Delete Account.
//  Sprint 16 (user center & settings)
//

import SwiftUI

@MainActor
@Observable
final class EditProfileViewModel {
    var name = ""
    var phone = ""
    var email = ""
    var currentPassword = ""
    var newPassword = ""
    var pin = ""
    var askPin = false
    var isSaving = false
    var errorMessage: String?
    var saved = false
    private var original: AppUser?

    func load(_ user: AppUser?) {
        guard original == nil, let user else { return }
        original = user
        name = user.name; phone = user.phone; email = user.email
    }

    var detailsChanged: Bool {
        guard let o = original else { return false }
        return name.trimmed != o.name || phone.trimmed != o.phone || email.trimmed.lowercased() != o.email
    }

    var canSave: Bool {
        (detailsChanged || !newPassword.isEmpty) && Validators.isValidName(name) && Validators.isValidPhone(phone)
            && Validators.isValidEmail(email) && (newPassword.isEmpty || !currentPassword.isEmpty)
    }

    /// Step 1: email a PIN to the current address.
    func requestPin() async {
        if !newPassword.isEmpty, let problem = Validators.passwordProblem(newPassword) {
            errorMessage = problem; return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            try await AuthService().sendCode(email: original?.email ?? email, purpose: .profile)
            pin = ""
            askPin = true
        } catch { errorMessage = error.localizedDescription }
    }

    /// Step 2: verify the PIN, then apply the changes.
    func confirm() async {
        isSaving = true
        defer { isSaving = false }
        do {
            let token = try await AuthService().verifyCode(email: original?.email ?? email, code: pin, purpose: .profile)
            if !newPassword.isEmpty {
                try await AuthService().changePassword(current: currentPassword, new: newPassword)
            }
            if detailsChanged {
                try await ProfileService().updateProfile(name: name.trimmed, phone: phone.trimmed, email: email.trimmed.lowercased(), token: token)
            }
            saved = true
        } catch { errorMessage = error.localizedDescription }
    }
}

struct EditProfileView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var vm = EditProfileViewModel()

    var body: some View {
        Form {
            Section {
                AvatarView(name: vm.name, size: 88).frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            }
            Section("Details") {
                LabeledContent("Name") { TextField("Name", text: $vm.name).multilineTextAlignment(.trailing).textContentType(.name) }
                LabeledContent("Email") {
                    TextField("Email", text: $vm.email).multilineTextAlignment(.trailing)
                        .keyboardType(.emailAddress).textInputAutocapitalization(.never).textContentType(.emailAddress)
                }
                LabeledContent("Phone") {
                    TextField("Phone", text: $vm.phone).multilineTextAlignment(.trailing).keyboardType(.phonePad)
                }
            }
            Section {
                SecureField("Current password", text: $vm.currentPassword).textContentType(.password)
                SecureField("New password (optional)", text: $vm.newPassword).textContentType(.newPassword)
            } header: {
                Text("Password")
            } footer: {
                Text("For your security we'll email a PIN to confirm any change.")
            }
        }
        .navigationTitle("Edit Profile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Save") { Task { await vm.requestPin() } }
                .disabled(!vm.canSave || vm.isSaving)
        }
        .overlay { if vm.isSaving { ProgressView() } }
        .onAppear { vm.load(session.user) }
        .sheet(isPresented: $vm.askPin) {
            PinConfirmSheet(title: "Confirm Changes", email: session.user?.email ?? "", pin: $vm.pin,
                            isWorking: vm.isSaving, buttonTitle: "Confirm") {
                Task {
                    await vm.confirm()
                    if vm.saved { vm.askPin = false; dismiss() }
                }
            }
        }
        .errorAlert($vm.errorMessage)
    }
}

/// Reusable "enter the PIN we emailed you" sheet.
struct PinConfirmSheet: View {
    let title: String
    let email: String
    @Binding var pin: String
    var isWorking: Bool
    var buttonTitle: String
    var destructive = false
    var onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.l) {
                Image(systemName: destructive ? "exclamationmark.triangle.fill" : "envelope.badge.shield.half.filled")
                    .font(.system(size: 44)).foregroundStyle(destructive ? Color.novaDanger : Color.novaPrimary)
                Text("Enter the 6-digit PIN we sent to \(email).").multilineTextAlignment(.center).foregroundStyle(.secondary)
                CodeEntryField(code: $pin)
                Button(role: destructive ? .destructive : nil, action: onConfirm) {
                    Group { if isWorking { ProgressView() } else { Text(buttonTitle).fontWeight(.semibold) } }
                        .frame(maxWidth: .infinity, minHeight: Spacing.minTap)
                }
                .buttonStyle(.borderedProminent)
                .tint(destructive ? .red : .novaPrimary)
                .disabled(!Validators.isSixDigitCode(pin) || isWorking)
            }
            .padding(Spacing.l)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}

struct FeedbackView: View {
    @State private var rating = 0
    @State private var category = "Idea"
    @State private var message = ""
    @State private var includeDevice = true
    @State private var isSending = false
    @State private var sent = false
    @State private var errorMessage: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section("How's Study Nova working for you?") {
                HStack {
                    ForEach(1...5, id: \.self) { star in
                        Button { rating = star } label: {
                            Image(systemName: star <= rating ? "star.fill" : "star")
                                .font(.title).foregroundStyle(.yellow)
                                .frame(minWidth: Spacing.minTap, minHeight: Spacing.minTap)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(star) star\(star == 1 ? "" : "s")")
                        .accessibilityAddTraits(star == rating ? .isSelected : [])
                    }
                }
                .frame(maxWidth: .infinity)
            }
            Section("Category") {
                Picker("Category", selection: $category) {
                    ForEach(["Idea", "Bug", "Other"], id: \.self) { Text($0) }
                }
                .pickerStyle(.segmented)
            }
            Section("Message") {
                TextField("Tell us more…", text: $message, axis: .vertical).lineLimit(4...10)
            }
            Section {
                Toggle("Include device info", isOn: $includeDevice)
            } footer: {
                Text("Your feedback can be read by the app admin. Your name is not shown with it.")
            }
        }
        .navigationTitle("Send Feedback")
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Send Feedback", systemImage: "paperplane.fill", isLoading: isSending) {
                Task {
                    isSending = true
                    do {
                        try await ProfileService().sendFeedback(rating: rating, category: category, message: message.trimmed, includeDeviceInfo: includeDevice)
                        sent = true
                    } catch { errorMessage = error.localizedDescription }
                    isSending = false
                }
            }
            .disabled(rating == 0 || isSending)
            .padding(Spacing.m)
            .readableWidth()
        }
        .alert("Thank you!", isPresented: $sent) { Button("OK") { dismiss() } } message: { Text("Your feedback helps us improve Study Nova.") }
        .errorAlert($errorMessage)
    }
}

/// Apple requires in-app account deletion for apps that let you sign up.
struct DeleteAccountView: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var pin = ""
    @State private var askPin = false
    @State private var isWorking = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.l) {
                Image(systemName: "person.crop.circle.badge.xmark").font(.system(size: 52)).foregroundStyle(Color.novaDanger)
                Text("Delete Account?").font(.largeTitle.bold())
                Text("This permanently deletes your profile, uploaded files, generated materials, chat history and quiz history. Groups you own will be deleted too. This can't be undone.")
                    .foregroundStyle(.secondary)
                Spacer()
                Button(role: .destructive) {
                    Task {
                        isWorking = true
                        do { try await AuthService().sendCode(email: session.user?.email ?? "", purpose: .profile); askPin = true }
                        catch { errorMessage = error.localizedDescription }
                        isWorking = false
                    }
                } label: {
                    Text("Delete My Account").fontWeight(.semibold).frame(maxWidth: .infinity, minHeight: Spacing.minTap)
                }
                .buttonStyle(.borderedProminent).tint(.red)
                Button("Cancel") { dismiss() }.frame(maxWidth: .infinity, minHeight: Spacing.minTap)
            }
            .padding(Spacing.l)
            .readableWidth()
            .sheet(isPresented: $askPin) {
                PinConfirmSheet(title: "Confirm Deletion", email: session.user?.email ?? "", pin: $pin,
                                isWorking: isWorking, buttonTitle: "Delete Permanently", destructive: true) {
                    Task {
                        isWorking = true
                        do {
                            let token = try await AuthService().verifyCode(email: session.user?.email ?? "", code: pin, purpose: .profile)
                            try await ProfileService().deleteAccount(token: token)
                            session.signOut()
                        } catch { errorMessage = error.localizedDescription }
                        isWorking = false
                    }
                }
            }
            .errorAlert($errorMessage)
        }
    }
}
