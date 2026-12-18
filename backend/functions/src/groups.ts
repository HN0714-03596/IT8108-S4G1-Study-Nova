// Study groups: create (faculty), join by code, leave, remove member,
// delete, and share generated material with a group.
// Sprint 10 (groups), Sprint 12 (members)

import { onCall, HttpsError } from "firebase-functions/v2/https";
import { db, bucket, FieldValue, requireAuth, requireFaculty, reserveCode, str, awardTrophy } from "./util";

export const createGroup = onCall(async (req) => {
  const uid = requireAuth(req);
  const owner = await requireFaculty(uid);
  const name = str(req.data?.name, "Group name", 80);
  const courseCode = str(req.data?.courseCode, "Course code", 20).toUpperCase();
  const details = typeof req.data?.details === "string" ? req.data.details.trim().slice(0, 500) : "";

  const ref = db.collection("groups").doc();
  const code = await reserveCode("groupCodes", ref.id);
  const now = FieldValue.serverTimestamp();
  await ref.set({
    name, courseCode, details, code,
    ownerId: uid, ownerName: owner.get("name"),
    memberIds: [uid], memberCount: 1, createdAt: now,
  });
  await ref.collection("members").doc(uid).set({
    uid, name: owner.get("name"), email: owner.get("email"), role: "faculty",
    joinedAt: now, quizzesTaken: 0, averageScore: 0,
  });
  return { id: ref.id, code };
});

export const joinGroup = onCall(async (req) => {
  const uid = requireAuth(req);
  const code = str(req.data?.code, "Code", 6);
  const codeSnap = await db.doc(`groupCodes/${code}`).get();
  if (!codeSnap.exists) throw new HttpsError("not-found", "No group uses that code. Check it with your tutor.");
  const groupId = codeSnap.get("targetId") as string;
  const groupRef = db.doc(`groups/${groupId}`);
  const user = await db.doc(`users/${uid}`).get();

  await db.runTransaction(async (tx) => {
    const group = await tx.get(groupRef);
    if (!group.exists) throw new HttpsError("not-found", "This group no longer exists.");
    if ((group.get("memberIds") as string[]).includes(uid)) return; // already a member
    tx.update(groupRef, { memberIds: FieldValue.arrayUnion(uid), memberCount: FieldValue.increment(1) });
    tx.set(groupRef.collection("members").doc(uid), {
      uid, name: user.get("name"), email: user.get("email"), role: user.get("role") ?? "student",
      joinedAt: FieldValue.serverTimestamp(), quizzesTaken: 0, averageScore: 0,
    });
  });
  await awardTrophy(uid, "social");
  return { groupId };
});

async function removeFromGroup(groupId: string, memberId: string) {
  const groupRef = db.doc(`groups/${groupId}`);
  await db.runTransaction(async (tx) => {
    const group = await tx.get(groupRef);
    if (!group.exists || !(group.get("memberIds") as string[]).includes(memberId)) return;
    tx.update(groupRef, { memberIds: FieldValue.arrayRemove(memberId), memberCount: FieldValue.increment(-1) });
    tx.delete(groupRef.collection("members").doc(memberId));
  });
}

export const leaveGroup = onCall(async (req) => {
  const uid = requireAuth(req);
  const groupId = str(req.data?.groupId, "Group", 100);
  const group = await db.doc(`groups/${groupId}`).get();
  if (group.get("ownerId") === uid) throw new HttpsError("failed-precondition", "Owners can't leave. Delete the group instead.");
  await removeFromGroup(groupId, uid);
  return { ok: true };
});

export const removeMember = onCall(async (req) => {
  const uid = requireAuth(req);
  const groupId = str(req.data?.groupId, "Group", 100);
  const memberId = str(req.data?.memberId, "Member", 100);
  const group = await db.doc(`groups/${groupId}`).get();
  if (group.get("ownerId") !== uid) throw new HttpsError("permission-denied", "Only the group owner can remove members.");
  if (memberId === uid) throw new HttpsError("failed-precondition", "You can't remove yourself.");
  await removeFromGroup(groupId, memberId);
  return { ok: true };
});

export async function deleteGroupData(groupId: string) {
  const ref = db.doc(`groups/${groupId}`);
  const code = (await ref.get()).get("code");
  if (code) await db.doc(`groupCodes/${code}`).delete();
  await bucket().deleteFiles({ prefix: `groups/${groupId}/` });
  await db.recursiveDelete(ref);
}

export const deleteGroup = onCall(async (req) => {
  const uid = requireAuth(req);
  const groupId = str(req.data?.groupId, "Group", 100);
  const group = await db.doc(`groups/${groupId}`).get();
  if (group.get("ownerId") !== uid) throw new HttpsError("permission-denied", "Only the group owner can delete it.");
  await deleteGroupData(groupId);
  return { ok: true };
});

/** Faculty shares a generated summary / flashcards / quiz with a group for a given week. */
export const shareGenerated = onCall(async (req) => {
  const uid = requireAuth(req);
  const groupId = str(req.data?.groupId, "Group", 100);
  const generatedId = str(req.data?.generatedId, "Material", 100);
  const week = Math.min(16, Math.max(1, Number(req.data?.week) || 1));
  const group = await db.doc(`groups/${groupId}`).get();
  if (group.get("ownerId") !== uid) throw new HttpsError("permission-denied", "Only the group owner can share materials.");
  const generated = await db.doc(`users/${uid}/generated/${generatedId}`).get();
  if (!generated.exists) throw new HttpsError("not-found", "That material no longer exists.");

  // A copy lives in the group so members can open it (and it survives if the owner deletes theirs).
  await db.doc(`groups/${groupId}/shared/${generatedId}`).set(generated.data()!);
  await db.collection(`groups/${groupId}/materials`).add({
    name: generated.get("title"), kind: "other", week, storagePath: "",
    sizeBytes: 0, uploadedBy: uid, createdAt: FieldValue.serverTimestamp(), generatedId,
  });
  return { ok: true };
});
