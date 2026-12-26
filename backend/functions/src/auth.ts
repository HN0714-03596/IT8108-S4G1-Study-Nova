// Accounts: email verification codes, registration (role assignment),
// password reset with a code, and profile updates.
// Sprint 3 (registration + roles), Sprint 4 (forgot password), Sprint 16 (edit profile)

import { onCall, HttpsError } from "firebase-functions/v2/https";
import { db, auth, FieldValue, roleForEmail, requireAuth, sixDigits, sha256, randomToken, str, EMAIL_RE, sendMail } from "./util";

type Purpose = "register" | "reset" | "profile";
const PURPOSES: Purpose[] = ["register", "reset", "profile"];
const CODE_TTL_MS = 10 * 60 * 1000;      // codes last 10 minutes
const TOKEN_TTL_MS = 15 * 60 * 1000;     // verified tokens last 15 minutes
const RESEND_WAIT_MS = 30 * 1000;        // 30 s between emails
const MAX_ATTEMPTS = 5;                  // wrong guesses before the code is burned

function parsePurpose(value: unknown): Purpose {
  if (!PURPOSES.includes(value as Purpose)) throw new HttpsError("invalid-argument", "Unknown purpose.");
  return value as Purpose;
}

function parseEmail(value: unknown): string {
  const email = str(value, "Email", 200).toLowerCase();
  if (!EMAIL_RE.test(email)) throw new HttpsError("invalid-argument", "Enter a valid email address.");
  return email;
}

async function emailExists(email: string) {
  try { await auth.getUserByEmail(email); return true; } catch { return false; }
}

/** Emails a 6-digit code. Errors use the exact wording from the design document. */
export const sendEmailCode = onCall(async (req) => {
  const email = parseEmail(req.data?.email);
  const purpose = parsePurpose(req.data?.purpose);

  if (purpose === "register" && (await emailExists(email))) {
    throw new HttpsError("already-exists", "An account with this email already exists.");
  }
  if (purpose === "reset" && !(await emailExists(email))) {
    throw new HttpsError("not-found", "Email not found");
  }
  if (purpose === "profile") {
    const uid = requireAuth(req);
    const user = await auth.getUser(uid);
    if (user.email !== email) throw new HttpsError("permission-denied", "Use your account email.");
  }

  const ref = db.doc(`emailCodes/${purpose}_${sha256(email)}`);
  const existing = await ref.get();
  const lastSent = existing.get("sentAt")?.toMillis?.() ?? 0;
  if (Date.now() - lastSent < RESEND_WAIT_MS) {
    throw new HttpsError("resource-exhausted", "Please wait 30 seconds before asking for another code.");
  }

  const code = sixDigits();
  await ref.set({
    email, purpose,
    codeHash: sha256(`${email}:${code}`),
    attempts: 0,
    sentAt: FieldValue.serverTimestamp(),
    expiresAt: new Date(Date.now() + CODE_TTL_MS),
  });

  const what = purpose === "register" ? "verify your email" : purpose === "reset" ? "reset your password" : "confirm your account change";
  await sendMail(email, `Your Study Nova code: ${code}`,
    `Use ${code} to ${what}. It expires in 10 minutes. If you didn't ask for this, you can ignore this email.`);
  return { ok: true };
});

/** Checks a code and returns a short-lived token proving the email was verified. */
export const verifyEmailCode = onCall(async (req) => {
  const email = parseEmail(req.data?.email);
  const purpose = parsePurpose(req.data?.purpose);
  const code = str(req.data?.code, "Code", 6);

  const ref = db.doc(`emailCodes/${purpose}_${sha256(email)}`);
  const token = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError("not-found", "Invalid code");
    const data = snap.data()!;
    if (data.expiresAt.toMillis() < Date.now()) {
      tx.delete(ref);
      throw new HttpsError("deadline-exceeded", "This code has expired. Ask for a new one.");
    }
    if (data.attempts >= MAX_ATTEMPTS) {
      tx.delete(ref);
      throw new HttpsError("resource-exhausted", "Too many wrong codes. Ask for a new one.");
    }
    if (data.codeHash !== sha256(`${email}:${code}`)) {
      tx.update(ref, { attempts: FieldValue.increment(1) });
      return null;
    }
    tx.delete(ref);
    const value = randomToken();
    tx.set(db.doc(`verifiedTokens/${sha256(value)}`), { email, purpose, expiresAt: new Date(Date.now() + TOKEN_TTL_MS) });
    return value;
  });
  if (!token) throw new HttpsError("invalid-argument", "Invalid code");
  return { token };
});

/** Consumes a verified token; throws if it's missing, expired or for another email/purpose. */
export async function consumeToken(token: unknown, email: string, purpose: Purpose) {
  const ref = db.doc(`verifiedTokens/${sha256(str(token, "Token", 100))}`);
  const snap = await ref.get();
  if (!snap.exists || snap.get("email") !== email || snap.get("purpose") !== purpose || snap.get("expiresAt").toMillis() < Date.now()) {
    throw new HttpsError("permission-denied", "Your verification expired. Please start again.");
  }
  await ref.delete();
}

/** Creates users/{uid} after Firebase Auth created the account. The role comes from the verified email. */
export const completeRegistration = onCall(async (req) => {
  const uid = requireAuth(req);
  const user = await auth.getUser(uid);
  const email = (user.email ?? "").toLowerCase();
  await consumeToken(req.data?.token, email, "register");

  const name = str(req.data?.name, "Name", 80);
  const phone = str(req.data?.phone, "Phone", 20);
  const role = roleForEmail(email);

  await auth.updateUser(uid, { emailVerified: true, displayName: name });
  await auth.setCustomUserClaims(uid, { role });
  const now = FieldValue.serverTimestamp();
  await db.doc(`users/${uid}`).set({ name, email, phone, role, createdAt: now, streak: 0, trophyIDs: [] });
  await db.doc(`publicProfiles/${uid}`).set({ name, role, trophyIDs: [] });
  return { ok: true };
});

export const resetPasswordWithCode = onCall(async (req) => {
  const email = parseEmail(req.data?.email);
  const newPassword = str(req.data?.newPassword, "Password", 128);
  if (newPassword.length < 8 || !/[A-Za-z]/.test(newPassword) || !/\d/.test(newPassword)) {
    throw new HttpsError("invalid-argument", "Use at least 8 characters with a letter and a number.");
  }
  await consumeToken(req.data?.token, email, "reset");
  const user = await auth.getUserByEmail(email);
  await auth.updateUser(user.uid, { password: newPassword });
  await auth.revokeRefreshTokens(user.uid);   // log out other devices
  return { ok: true };
});

/** Edit Profile, after the user confirmed the emailed PIN. */
export const updateProfile = onCall(async (req) => {
  const uid = requireAuth(req);
  const current = await auth.getUser(uid);
  const currentEmail = (current.email ?? "").toLowerCase();
  await consumeToken(req.data?.token, currentEmail, "profile");

  const name = str(req.data?.name, "Name", 80);
  const phone = str(req.data?.phone, "Phone", 20);
  const email = parseEmail(req.data?.email);
  const update: Record<string, unknown> = { name, phone };

  if (email !== currentEmail) {
    if (await emailExists(email)) throw new HttpsError("already-exists", "That email is already in use.");
    const profile = await db.doc(`users/${uid}`).get();
    // An admin stays admin when they change their email.
    const role = profile.get("role") === "admin" ? "admin" : roleForEmail(email);
    // The PIN only proves they own the current email, so a new faculty address can't make them faculty.
    if (role === "faculty" && profile.get("role") !== "faculty") {
      throw new HttpsError("permission-denied", "That is a faculty email. Register a new account with it instead.");
    }
    await auth.updateUser(uid, { email });
    await auth.setCustomUserClaims(uid, { role });
    update.email = email;
    update.role = role;
  }
  await auth.updateUser(uid, { displayName: name });
  await db.doc(`users/${uid}`).update(update);
  await db.doc(`publicProfiles/${uid}`).set({ name, ...(update.role ? { role: update.role } : {}) }, { merge: true });

  // Keep the name shown in group member lists up to date.
  const memberships = await db.collectionGroup("members").where("uid", "==", uid).get();
  await Promise.all(memberships.docs.map((d) => d.ref.update({ name })));
  return { ok: true };
});
