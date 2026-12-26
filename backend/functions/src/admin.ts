// Admin: totals, feedback and turning accounts off or on.
// These functions return only what is listed here. The security rules give the
// admin no extra access, so files, chats, results and contact details stay private.

import { onCall, HttpsError } from "firebase-functions/v2/https";
import { db, auth, FieldValue, requireAuth, str } from "./util";

const ROLES = ["student", "faculty", "admin"];

/** Throws unless the caller's profile has the admin role, which is only set in the Firebase console. */
async function requireAdmin(uid: string) {
  const user = await db.doc(`users/${uid}`).get();
  if (user.get("role") !== "admin") throw new HttpsError("permission-denied", "Only the admin can do this.");
}

/** Totals only. */
export const adminOverview = onCall(async (req) => {
  await requireAdmin(requireAuth(req));
  const users = db.collection("users");
  const [students, faculty, turnedOff, groups, feedback] = await Promise.all([
    users.where("role", "==", "student").count().get(),
    users.where("role", "==", "faculty").count().get(),
    users.where("disabled", "==", true).count().get(),
    db.collection("groups").count().get(),
    db.collection("feedback").count().get(),
  ]);
  return {
    students: students.data().count, faculty: faculty.data().count, turnedOff: turnedOff.data().count,
    groups: groups.data().count, feedback: feedback.data().count,
  };
});

/** Name, role and whether the account is on. No email, phone or activity. */
export const adminListUsers = onCall(async (req) => {
  await requireAdmin(requireAuth(req));
  const snap = await db.collection("users").select("name", "role", "disabled").orderBy("name").limit(500).get();
  return {
    users: snap.docs.map((d) => ({
      id: d.id,
      name: String(d.get("name")),
      role: ROLES.includes(d.get("role")) ? d.get("role") : "student",
      disabled: d.get("disabled") === true,
    })),
  };
});

/** The newest feedback, without who sent it. */
export const adminListFeedback = onCall(async (req) => {
  await requireAdmin(requireAuth(req));
  const snap = await db.collection("feedback").orderBy("createdAt", "desc").limit(100).get();
  return {
    feedback: snap.docs.map((d) => ({
      id: d.id,
      rating: Math.min(5, Math.max(0, Math.round(Number(d.get("rating")) || 0))),
      category: String(d.get("category") ?? "Other").slice(0, 40),
      message: String(d.get("message") ?? "").slice(0, 4000),
      sentAt: d.get("createdAt")?.toMillis?.() ?? 0,
    })),
  };
});

/** Turns an account off or on, and records which admin did it and when. */
export const adminSetAccount = onCall(async (req) => {
  const uid = requireAuth(req);
  await requireAdmin(uid);
  const targetId = str(req.data?.userId, "User", 128);
  if (targetId.includes("/")) throw new HttpsError("invalid-argument", "Unknown user.");
  const disabled = req.data?.disabled;
  if (typeof disabled !== "boolean") throw new HttpsError("invalid-argument", "Choose on or off.");

  const target = await db.doc(`users/${targetId}`).get();
  if (!target.exists) throw new HttpsError("not-found", "This account no longer exists.");
  if (targetId === uid || target.get("role") === "admin") {
    throw new HttpsError("permission-denied", "An admin account can't be turned off here.");
  }

  await auth.updateUser(targetId, { disabled });
  if (disabled) await auth.revokeRefreshTokens(targetId);
  const batch = db.batch();
  batch.update(target.ref, { disabled });
  batch.set(db.collection("adminLog").doc(), {
    adminId: uid, targetId, action: disabled ? "turned off" : "turned on", at: FieldValue.serverTimestamp(),
  });
  await batch.commit();
  return { ok: true };
});
