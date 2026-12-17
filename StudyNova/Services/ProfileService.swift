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
}
