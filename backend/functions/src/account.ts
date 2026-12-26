// Account deletion and background triggers (trophies, group stats).
// Sprint 15 (achievements), Sprint 16 (delete account)

import { onDocumentCreated } from "firebase-functions/v2/firestore";
import { db, awardTrophy } from "./util";
import { onCall } from "firebase-functions/v2/https";
import { auth, bucket, FieldValue, requireAuth } from "./util";
import { consumeToken } from "./auth";
import { deleteGroupData } from "./groups";

/** Deletes everything about the user (Apple App Review guideline 5.1.1(v)). */
export const deleteAccount = onCall({ timeoutSeconds: 300 }, async (req) => {
  const uid = requireAuth(req);
  const user = await auth.getUser(uid);
  await consumeToken(req.data?.token, (user.email ?? "").toLowerCase(), "profile");

  // Groups they own are deleted; memberships elsewhere are removed.
  const groups = await db.collection("groups").where("memberIds", "array-contains", uid).get();
  for (const g of groups.docs) {
    if (g.get("ownerId") === uid) {
      await deleteGroupData(g.id);
    } else {
      await g.ref.update({ memberIds: FieldValue.arrayRemove(uid), memberCount: FieldValue.increment(-1) });
      await g.ref.collection("members").doc(uid).delete();
      // Sprint 20: also remove what they handed in for the group's assignments.
      const assignments = await g.ref.collection("assignments").get();
      await Promise.all(assignments.docs.map((a) => a.ref.collection("submissions").doc(uid).delete()));
    }
  }
  await bucket().deleteFiles({ prefix: `users/${uid}/` });
  await db.recursiveDelete(db.doc(`users/${uid}`));
  await db.doc(`publicProfiles/${uid}`).delete();
  await auth.deleteUser(uid);
  return { ok: true };
});

/** When a quiz attempt is saved: award trophies and update group member stats. */
export const onAttemptCreated = onDocumentCreated("users/{uid}/attempts/{attemptId}", async (event) => {
  const uid = event.params.uid;
  const attempt = event.data?.data();
  if (!attempt) return;

  await awardTrophy(uid, "first_quiz");
  if (attempt.total > 0 && attempt.correct === attempt.total) await awardTrophy(uid, "perfect");

  const user = await db.doc(`users/${uid}`).get();
  if ((user.get("streak") ?? 0) >= 7) await awardTrophy(uid, "streak7");

  // Average score across all attempts, shown on member lists and profiles.
  const all = await db.collection(`users/${uid}/attempts`).get();
  const scores = all.docs.map((d) => (d.get("total") ? d.get("correct") / d.get("total") : 0));
  const average = scores.reduce((a, b) => a + b, 0) / Math.max(scores.length, 1);
  const memberships = await db.collectionGroup("members").where("uid", "==", uid).get();
  await Promise.all(memberships.docs.map((m) => m.ref.update({ quizzesTaken: scores.length, averageScore: average })));
});
