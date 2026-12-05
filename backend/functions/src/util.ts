// Shared helpers for all Cloud Functions.
// Sprint 5 (backend structure)

import { initializeApp } from "firebase-admin/app";
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { getAuth } from "firebase-admin/auth";
import { getStorage } from "firebase-admin/storage";
import { HttpsError, CallableRequest } from "firebase-functions/v2/https";
import { randomInt, createHash, randomBytes } from "node:crypto";

initializeApp();
export const db = getFirestore();
export const auth = getAuth();
export const bucket = () => getStorage().bucket();
export { FieldValue };

/** Email domains that make an account Faculty. Keep in sync with AppConfig.facultyDomains. */
export const FACULTY_DOMAINS = new Set(["polytechnic.bh"]);
export const roleForEmail = (email: string) =>
  FACULTY_DOMAINS.has(email.toLowerCase().split("@").pop() ?? "") ? "faculty" : "student";

/** Throws unless the caller is signed in. Returns the uid. */
export function requireAuth(req: CallableRequest<unknown>, allowGuest = false): string {
  const uid = req.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "Please log in again.");
  const provider = (req.auth?.token as { firebase?: { sign_in_provider?: string } }).firebase?.sign_in_provider;
  if (!allowGuest && provider === "anonymous") {
    throw new HttpsError("permission-denied", "Create an account to use this feature.");
  }
  return uid;
}

export const isGuest = (req: CallableRequest<unknown>) =>
  (req.auth?.token as { firebase?: { sign_in_provider?: string } })?.firebase?.sign_in_provider === "anonymous";

export async function requireFaculty(uid: string) {
  const user = await db.doc(`users/${uid}`).get();
  if (user.get("role") !== "faculty") {
    throw new HttpsError("permission-denied", "Only faculty can do this.");
  }
  return user;
}

export const sixDigits = () => String(randomInt(0, 1_000_000)).padStart(6, "0");
export const sha256 = (text: string) => createHash("sha256").update(text).digest("hex");
export const randomToken = () => randomBytes(24).toString("hex");

export function str(value: unknown, field: string, max = 500): string {
  if (typeof value !== "string" || !value.trim()) throw new HttpsError("invalid-argument", `${field} is required.`);
  if (value.length > max) throw new HttpsError("invalid-argument", `${field} is too long.`);
  return value.trim();
}

export const EMAIL_RE = /^[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$/;

/**
 * Sends an email using the "Trigger Email from Firestore" Firebase
 * extension: writing a document to the `mail` collection sends it.
 */
export async function sendMail(to: string, subject: string, text: string, html?: string) {
  await db.collection("mail").add({ to, message: { subject, text, html: html ?? text } });
}

/** Adds a trophy to the user's private and public profiles. */
export async function awardTrophy(uid: string, trophyId: string) {
  await Promise.all([
    db.doc(`users/${uid}`).set({ trophyIDs: FieldValue.arrayUnion(trophyId) }, { merge: true }),
    db.doc(`publicProfiles/${uid}`).set({ trophyIDs: FieldValue.arrayUnion(trophyId) }, { merge: true }),
  ]);
}

/** Reserves a unique 6-digit code in `collection/{code}` pointing to `targetId`. */
export async function reserveCode(collection: string, targetId: string): Promise<string> {
  for (let attempt = 0; attempt < 10; attempt++) {
    const code = sixDigits();
    const ref = db.doc(`${collection}/${code}`);
    const ok = await db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      if (snap.exists) return false;
      tx.set(ref, { targetId, createdAt: FieldValue.serverTimestamp() });
      return true;
    });
    if (ok) return code;
  }
  throw new HttpsError("resource-exhausted", "Couldn't create a code. Please try again.");
}
