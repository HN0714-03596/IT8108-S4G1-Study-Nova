//
//  GroupService.swift
//  StudyNova
//
//  Study groups: create (faculty only, server makes a unique 6-digit
//  code), join by code / QR, list members, share materials by week,
//  remove members, delete groups.
//  Sprint 10 (groups), Sprint 12 (members)
//

import Foundation
import FirebaseFirestore
import FirebaseStorage

struct GroupService {
    /// Groups the user owns or has joined. The server keeps a memberIds
    /// array on each group document so one query is enough.
    func myGroupsStream() throws -> AsyncThrowingStream<[StudyGroup], Error> {
        FS.listen(FS.groups.whereField("memberIds", arrayContains: try FS.uid))
    }

    func groupStream(_ id: String) -> AsyncThrowingStream<StudyGroup?, Error> {
        FS.listen(FS.groups.document(id))
    }

    func membersStream(_ groupId: String) -> AsyncThrowingStream<[GroupMember], Error> {
        FS.listen(FS.groups.document(groupId).collection("members").order(by: "name"))
    }

    func materialsStream(_ groupId: String) -> AsyncThrowingStream<[GroupMaterial], Error> {
        FS.listen(FS.groups.document(groupId).collection("materials").order(by: "week", descending: true))
    }

    func createGroup(name: String, courseCode: String, details: String) async throws -> String {
        struct Req: Codable { let name: String; let courseCode: String; let details: String }
        struct Res: Codable { let id: String; let code: String }
        return try await CloudFunctions.call("createGroup", Req(name: name, courseCode: courseCode, details: details), as: Res.self).id
    }

    /// Server looks up the code, so students can't list every group.
    func joinGroup(code: String) async throws -> String {
        struct Req: Codable { let code: String }
        struct Res: Codable { let groupId: String }
        return try await CloudFunctions.call("joinGroup", Req(code: code), as: Res.self).groupId
    }

    func leaveGroup(_ groupId: String) async throws {
        struct Req: Codable { let groupId: String }
        _ = try await CloudFunctions.call("leaveGroup", Req(groupId: groupId), as: OKResponse.self)
    }

    func removeMember(_ memberId: String, from groupId: String) async throws {
        struct Req: Codable { let groupId: String; let memberId: String }
        _ = try await CloudFunctions.call("removeMember", Req(groupId: groupId, memberId: memberId), as: OKResponse.self)
    }

    func deleteGroup(_ groupId: String) async throws {
        struct Req: Codable { let groupId: String }
        _ = try await CloudFunctions.call("deleteGroup", Req(groupId: groupId), as: OKResponse.self)
    }

    func updateGroup(_ groupId: String, name: String, details: String) async throws {
        try await FS.groups.document(groupId).updateData(["name": name, "details": details])
    }

    /// Faculty shares one of their uploaded files with the group for a week.
    func share(_ material: StudyMaterial, week: Int, to groupId: String) async throws {
        let uid = try FS.uid
        let doc = FS.groups.document(groupId).collection("materials").document()
        let path = "groups/\(groupId)/materials/\(doc.documentID)/\(material.name)"
        // Copy the file so it stays available if the owner deletes theirs.
        let data = try await Storage.storage().reference(withPath: material.storagePath).data(maxSize: Int64(AppConfig.maxUploadBytes))
        let meta = StorageMetadata(); meta.contentType = material.contentType
        _ = try await Storage.storage().reference(withPath: path).putDataAsync(data, metadata: meta)
        let item = GroupMaterial(name: material.name, kind: material.kind, week: week, storagePath: path,
                                 sizeBytes: material.sizeBytes, uploadedBy: uid, createdAt: Date())
        try doc.setData(from: item)
    }

    func shareGenerated(_ generated: GeneratedMaterial, week: Int, to groupId: String) async throws {
        struct Req: Codable { let groupId: String; let generatedId: String; let week: Int }
        _ = try await CloudFunctions.call("shareGenerated", Req(groupId: groupId, generatedId: generated.id ?? "", week: week), as: OKResponse.self)
    }

    /// Opens the group's copy of a shared summary, flashcard set or quiz.
    func sharedMaterial(_ generatedId: String, in groupId: String) async throws -> GeneratedMaterial {
        var item = try await FS.groups.document(groupId).collection("shared").document(generatedId)
            .getDocument(as: GeneratedMaterial.self)
        // The copy includes the cards the owner already knows. Members start
        // fresh, and without an id the owner's own progress isn't overwritten.
        if item.type == .flashcards {
            item.knownCardIds = nil
            item.id = nil
        }
        return item
    }

    /// A member's public profile (name, role, quiz stats) - Feature 17.
    func memberProfile(groupId: String, memberId: String) async throws -> GroupMember {
        try await FS.groups.document(groupId).collection("members").document(memberId).getDocument(as: GroupMember.self)
    }
}
