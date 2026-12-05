/*
IT8108-S4G1-Study-Nova/DesignSystem/Components.swift
@author Habib Ahmed 202403596

Sprint (1)

Reusale components
panel: primary/ secondary
tinted buttons
labelled text fields
6-digit code fields
cards
empty states
*/

import SwiftUI

// MARK: - Buttons

// Full width primary action (Log In, Continue).
// Use iOS 26+ Liquid Glass style.
struct PrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    var isLoading = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.s) {
                if isLoading { ProgressView().tint(.white) }
                else if let systemImage { Image(systemName: systemImage) }
                Text(title).fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity, minHeight: Spacing.minTap)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .disabled(isLoading)
    }
}

struct SecondaryButton: View {
    let title: String
    var systemImage: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(title).fontWeight(.semibold)
            } icon: {
                if let systemImage { Image(systemName: systemImage) }
            }
            .frame(maxWidth: .infinity, minHeight: Spacing.minTap)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
    }
}

// MARK: - Text fields

// Labelled field. 
// The label sits above the field so it stays visible while typing
struct NovaTextField: View {
    let label: String
    @Binding var text: String
    var prompt: String = ""
    var isSecure = false
    var keyboard: UIKeyboardType = .default
    var contentType: UITextContentType? = nil
    var error: String? = nil
    @State private var reveal = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(label).font(.subheadline).foregroundStyle(.secondary)
            HStack {
                Group {
                    if isSecure && !reveal {
                        SecureField(prompt, text: $text)
                    } else {
                        TextField(prompt, text: $text)
                    }
                }
                .keyboardType(keyboard)
                .textContentType(contentType)
                .textInputAutocapitalization(keyboard == .emailAddress || isSecure ? .never : .words)
                .autocorrectionDisabled(keyboard == .emailAddress || isSecure)

                if isSecure {
                    Button { reveal.toggle() } label: {
                        Image(systemName: reveal ? "eye.slash" : "eye")
                            .foregroundStyle(.secondary)
                            .frame(minWidth: Spacing.minTap, minHeight: Spacing.minTap)
                    }
                    .accessibilityLabel(reveal ? "Hide password" : "Show password")
                }
            }
            .padding(.horizontal, Spacing.m)
            .frame(minHeight: 48)
            .background(Color.novaCard, in: .rect(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(error == nil ? Color.clear : Color.novaDanger, lineWidth: 1)
            }
            if let error {
                Label(error, systemImage: "exclamationmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(Color.novaDanger)
                    .accessibilityLabel("Error: \(error)")
            }
        }
    }
}

// MARK: - 6-digit code entry

// One-time-code entry used for:
// (email verification, password reset, group codes, and live quiz room codes).
// A single hidden TextField keeps paste and "From Messages/Mail" AutoFill working, 
// while the boxes draw each digit.
struct CodeEntryField: View {
    @Binding var code: String
    var length = 6
    var isError = false
    var autoFocus = true
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            TextField("", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($focused)
                .opacity(0.02)
                .onChange(of: code) { _, new in
                    let digits = new.filter(\.isNumber)
                    code = String(digits.prefix(length))
                }
                .accessibilityLabel("\(length) digit code")

            HStack(spacing: Spacing.s) {
                ForEach(0..<length, id: \.self) { index in
                    let chars = Array(code)
                    let char = index < chars.count ? String(chars[index]) : ""
                    Text(char)
                        .font(.title2.monospacedDigit().weight(.semibold))
                        .frame(width: 46, height: 56)
                        .background(Color.novaCard, in: .rect(cornerRadius: 10))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(borderColor(index: index, filled: !char.isEmpty), lineWidth: 2)
                        }
                }
            }
            .accessibilityHidden(true)
            .onTapGesture { focused = true }
        }
        .onAppear { if autoFocus { focused = true } }
    }

    private func borderColor(index: Int, filled: Bool) -> Color {
        if isError { return .novaDanger }
        if focused && index == code.count { return .novaPrimary }
        return filled ? .novaPrimary.opacity(0.5) : .clear
    }
}

// MARK: - Cards, headers, states

struct NovaCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.novaCard, in: .rect(cornerRadius: 16))
    }
}

struct SectionHeader: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action).font(.subheadline)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

struct AvatarView: View {
    let name: String
    var size: CGFloat = 40
    var color: Color = .novaPrimary

    private var initials: String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }

    var body: some View {
        Text(initials.isEmpty ? "?" : initials)
            .font(.system(size: size * 0.4, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: .circle)
            .accessibilityHidden(true)
    }
}
struct RoleBadge: View {
    let role: UserRole
    var body: some View {
        Text(role.title)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, Spacing.s)
            .padding(.vertical, 2)
            .background(role.color.opacity(0.15), in: .capsule)
            .foregroundStyle(role.color)
    }
}

// Shows an error message as an alert.
// Used by every view model.
struct ErrorAlert: ViewModifier {
    @Binding var message: String?
    func body(content: Content) -> some View {
        content.alert("Something went wrong",
                      isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }
}

extension View {
    func errorAlert(_ message: Binding<String?>) -> some View { modifier(ErrorAlert(message: message)) }

    // Keeps forms at a readable width on iPad and centres them.
    func readableWidth() -> some View {
        frame(maxWidth: Spacing.formMaxWidth).frame(maxWidth: .infinity)
    }
}
