//
//  AuthService.swift
//  StudyNova
//
//  Everything to do with accounts: register (with email code), log in,
//  forgot password (with email code), guest sign-in, log out, delete.
//  Sprint 3 (register), Sprint 4 (log in / forgot password), Sprint 14 (guest)
//

import Foundation
import FirebaseAuth

/// A protocol so view models can be unit-tested with a fake service.
protocol AuthServicing: Sendable {
    func signIn(email: String, password: String) async throws
    func sendCode(email: String, purpose: CodePurpose) async throws
    func verifyCode(email: String, code: String, purpose: CodePurpose) async throws -> String
    func register(email: String, password: String, name: String, phone: String, token: String) async throws
    func resetPassword(email: String, token: String, newPassword: String) async throws
    func signInAsGuest() async throws
    func signOut() throws
}

enum CodePurpose: String, Codable { case register, reset, profile }

struct AuthService: AuthServicing {
    private var auth: Auth { Auth.auth() }

    func signIn(email: String, password: String) async throws {
        do {
            try await auth.signIn(withEmail: email.trimmed.lowercased(), password: password)
        } catch {
            throw Self.friendly(error)
        }
    }

    /// Asks the server to email a 6-digit code. For `.reset` the server
    /// answers "Email not found" when no account uses that address.
    func sendCode(email: String, purpose: CodePurpose) async throws {
        struct Req: Codable { let email: String; let purpose: CodePurpose }
        _ = try await CloudFunctions.call("sendEmailCode", Req(email: email.trimmed.lowercased(), purpose: purpose), as: OKResponse.self)
    }

    /// Checks the code; the server returns a short-lived token that proves
    /// the email was verified, used by the next step.
    func verifyCode(email: String, code: String, purpose: CodePurpose) async throws -> String {
        struct Req: Codable { let email: String; let code: String; let purpose: CodePurpose }
        return try await CloudFunctions.call("verifyEmailCode", Req(email: email.trimmed.lowercased(), code: code, purpose: purpose), as: TokenResponse.self).token
    }

    func register(email: String, password: String, name: String, phone: String, token: String) async throws {
        do {
            try await auth.createUser(withEmail: email.trimmed.lowercased(), password: password)
        } catch {
            throw Self.friendly(error)
        }
        // The server creates users/{uid} and decides the role from the
        // verified email, so nobody can register themselves as faculty.
        struct Req: Codable { let name: String; let phone: String; let token: String }
        _ = try await CloudFunctions.call("completeRegistration", Req(name: name.trimmed, phone: phone.trimmed, token: token), as: OKResponse.self)
        // Refresh so the custom "role" claim set by the server is in the token.
        _ = try await auth.currentUser?.getIDTokenResult(forcingRefresh: true)
    }

    func resetPassword(email: String, token: String, newPassword: String) async throws {
        struct Req: Codable { let email: String; let token: String; let newPassword: String }
        _ = try await CloudFunctions.call("resetPasswordWithCode", Req(email: email.trimmed.lowercased(), token: token, newPassword: newPassword), as: OKResponse.self)
    }

    /// Guests (design doc: "join a group quiz using the QR code, not required
    /// to have an account") get an anonymous Firebase user.
    func signInAsGuest() async throws {
        try await auth.signInAnonymously()
    }

    func signOut() throws { try auth.signOut() }

    func changePassword(current: String, new: String) async throws {
        guard let user = auth.currentUser, let email = user.email else { return }
        let credential = EmailAuthProvider.credential(withEmail: email, password: current)
        do {
            try await user.reauthenticate(with: credential)
            try await user.updatePassword(to: new)
        } catch {
            throw Self.friendly(error)
        }
    }

    static let turnedOffMessage = "This account has been turned off by the admin."

    /// Maps Firebase Auth error codes to the messages shown in the design.
    static func friendly(_ error: Error) -> AppError {
        let code = AuthErrorCode(rawValue: (error as NSError).code)
        switch code {
        case .wrongPassword, .invalidCredential, .userNotFound, .invalidEmail:
            return .message("Invalid email or password.")
        case .userDisabled:
            return .message(turnedOffMessage)
        case .emailAlreadyInUse:
            return .message("An account with this email already exists.")
        case .weakPassword:
            return .message("Choose a stronger password (at least 8 characters with a number).")
        case .tooManyRequests:
            return .message("Too many attempts. Please wait a minute and try again.")
        case .networkError:
            return .message("You appear to be offline. Check your connection and try again.")
        case .requiresRecentLogin:
            return .message("For your security, please log in again and retry.")
        default:
            return AppError.from(error)
        }
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
