//
//  ProfileService.swift
//  StudyNova
//
//  User Center actions: edit profile (confirmed with an emailed PIN),
//  feedback, chat history management and account deletion.
//  Sprint 16 (user center & settings)
//

import Foundation
import UIKit
import FirebaseFirestore

struct ProfileService {
    /// Applies name/phone/email changes after the PIN emailed to the user
    /// has been verified (token from AuthService.verifyCode(.profile)).
    func updateProfile(name: String, phone: String, email: String, token: String) async throws {
        struct Req: Codable { let name: String; let phone: String; let email: String; let token: String }
        _ = try await CloudFunctions.call("updateProfile", Req(name: name, phone: phone, email: email, token: token), as: OKResponse.self)
    }

    func sendFeedback(rating: Int, category: String, message: String, includeDeviceInfo: Bool) async throws {
        var data: [String: Any] = [
            "uid": try FS.uid,
            "rating": rating,
            "category": category,
            "message": message,
            "createdAt": FieldValue.serverTimestamp(),
        ]
        if includeDeviceInfo {
            data["device"] = UIDevice.current.model
            data["system"] = UIDevice.current.systemVersion
            data["appVersion"] = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        }
        try await FS.feedback.addDocument(data: data)
    }

    // MARK: Chat history

    func chatsStream() throws -> AsyncThrowingStream<[ChatThread], Error> {
        FS.listen(FS.chats(try FS.uid).order(by: "updatedAt", descending: true))
    }

    func messagesStream(chatId: String) throws -> AsyncThrowingStream<[ChatMessage], Error> {
        FS.listen(FS.chats(try FS.uid).document(chatId).collection("messages").order(by: "createdAt"))
    }

    func renameChat(_ chatId: String, to title: String) async throws {
        try await FS.chats(try FS.uid).document(chatId).updateData(["title": title])
    }

    func deleteChat(_ chatId: String) async throws {
        struct Req: Codable { let chatId: String }
        _ = try await CloudFunctions.call("deleteChat", Req(chatId: chatId), as: OKResponse.self)
    }

    /// Apple requires apps with account creation to offer in-app deletion.
    /// The server deletes Firestore data, Storage files and the Auth user.
    func deleteAccount(token: String) async throws {
        struct Req: Codable { let token: String }
        _ = try await CloudFunctions.call("deleteAccount", Req(token: token), as: OKResponse.self)
    }
}
