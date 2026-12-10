//
//  FirestoreService.swift
//  StudyNova
//
//  Shared Firestore helpers: typed references and a live-query helper
//  that turns a snapshot listener into an AsyncThrowingStream, so views
//  can simply write `for try await items in ...` in a .task modifier and
//  the listener is removed automatically when the view disappears.
//  Sprint 5 (backend structure)
//

import Foundation
import FirebaseFirestore
import FirebaseAuth

enum FS {
    static let db = Firestore.firestore()

    static var uid: String {
        get throws {
            guard let id = Auth.auth().currentUser?.uid else { throw AppError.message("Please log in again.") }
            return id
        }
    }

    static func user(_ uid: String) -> DocumentReference { db.collection("users").document(uid) }
    static func materials(_ uid: String) -> CollectionReference { user(uid).collection("materials") }
    static func generated(_ uid: String) -> CollectionReference { user(uid).collection("generated") }
    static func chats(_ uid: String) -> CollectionReference { user(uid).collection("chats") }
    static func attempts(_ uid: String) -> CollectionReference { user(uid).collection("attempts") }
    static var groups: CollectionReference { db.collection("groups") }
    static var liveSessions: CollectionReference { db.collection("liveSessions") }
    static var feedback: CollectionReference { db.collection("feedback") }

    /// Live results of a query, decoded to `T`.
    static func listen<T: Decodable>(_ query: Query, as type: T.Type = T.self) -> AsyncThrowingStream<[T], Error> {
        AsyncThrowingStream { continuation in
            let registration = query.addSnapshotListener { snapshot, error in
                if let error { continuation.finish(throwing: AppError.from(error)); return }
                let items = snapshot?.documents.compactMap { try? $0.data(as: T.self) } ?? []
                continuation.yield(items)
            }
            continuation.onTermination = { _ in registration.remove() }
        }
    }

    /// Live value of a single document (nil when it doesn't exist).
    static func listen<T: Decodable>(_ document: DocumentReference, as type: T.Type = T.self) -> AsyncThrowingStream<T?, Error> {
        AsyncThrowingStream { continuation in
            let registration = document.addSnapshotListener { snapshot, error in
                if let error { continuation.finish(throwing: AppError.from(error)); return }
                continuation.yield(try? snapshot?.data(as: T.self))
            }
            continuation.onTermination = { _ in registration.remove() }
        }
    }
}
