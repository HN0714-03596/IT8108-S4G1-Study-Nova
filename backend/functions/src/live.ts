// Live, Kahoot-style group quiz. The server owns the answers and the
// scores: players only ever see questions with correctIndex = -1 until
// the host reveals each answer.
// Sprint 14 (live group quiz)

import { onCall, HttpsError } from "firebase-functions/v2/https";
import { db, FieldValue, requireAuth, isGuest, reserveCode, str, awardTrophy } from "./util";

export const hostLiveQuiz = onCall(async (req) => {
  const uid = requireAuth(req);
  const quizId = str(req.data?.quizId, "Quiz", 100);
  const quiz = await db.doc(`users/${uid}/generated/${quizId}`).get();
  if (!quiz.exists || quiz.get("type") !== "quiz") throw new HttpsError("not-found", "Quiz not found.");
  const user = await db.doc(`users/${uid}`).get();

  const all = (quiz.get("questions") ?? []) as Array<{ id: string; prompt: string; options: string[]; correctIndex: number; explanation: string }>;
  const count = Math.min(all.length, Math.max(1, Number(req.data?.questionCount) || all.length));
  const questions = all.slice(0, count);
  const seconds = Math.min(120, Math.max(5, Number(req.data?.secondsPerQuestion) || 20));

  const ref = db.collection("liveSessions").doc();
  const code = await reserveCode("liveCodes", ref.id);
  await ref.set({
    code, hostId: uid, hostName: user.get("name"),
    quizId, quizTitle: quiz.get("title"), sourceNames: quiz.get("sourceNames") ?? [],
    groupId: typeof req.data?.groupId === "string" ? req.data.groupId : null,
    secondsPerQuestion: seconds,
    // Hide answers from players.
    questions: questions.map((q) => ({ id: q.id, prompt: q.prompt, options: q.options, correctIndex: -1, explanation: "" })),
    status: "lobby", currentIndex: 0, questionStartedAt: null, revealedCorrectIndex: null,
    createdAt: FieldValue.serverTimestamp(),
  });
  await ref.collection("private").doc("answers").set({ correct: questions.map((q) => q.correctIndex) });
  return { sessionId: ref.id, code };
});

export const joinLiveQuiz = onCall(async (req) => {
  const uid = requireAuth(req, true); // guests allowed
  const code = str(req.data?.code, "Code", 6);
  const displayName = str(req.data?.displayName, "Name", 30);
  const codeSnap = await db.doc(`liveCodes/${code}`).get();
  if (!codeSnap.exists) throw new HttpsError("not-found", "No live quiz uses that code.");
  const sessionId = codeSnap.get("targetId") as string;
  const session = await db.doc(`liveSessions/${sessionId}`).get();
  if (!session.exists || session.get("status") === "finished") throw new HttpsError("failed-precondition", "This quiz has already finished.");
  if (session.get("hostId") === uid) return { sessionId };

  const player = db.doc(`liveSessions/${sessionId}/players/${uid}`);
  if (!(await player.get()).exists) {
    await player.set({
      name: displayName, isGuest: isGuest(req), score: 0, correct: 0,
      lastAnswerIndex: null, lastAnsweredQuestion: null, joinedAt: FieldValue.serverTimestamp(),
    });
  }
  return { sessionId };
});

export const controlLiveQuiz = onCall(async (req) => {
  const uid = requireAuth(req);
  const sessionId = str(req.data?.sessionId, "Session", 100);
  const action = str(req.data?.action, "Action", 10);
  const ref = db.doc(`liveSessions/${sessionId}`);
  const session = await ref.get();
  if (!session.exists) throw new HttpsError("not-found", "Quiz not found.");
  if (session.get("hostId") !== uid) throw new HttpsError("permission-denied", "Only the host can control the quiz.");
  const index = session.get("currentIndex") as number;
  const total = (session.get("questions") as unknown[]).length;

  switch (action) {
    case "start":
      await ref.update({ status: "question", currentIndex: 0, questionStartedAt: FieldValue.serverTimestamp(), revealedCorrectIndex: null });
      break;
    case "reveal": {
      const answers = (await ref.collection("private").doc("answers").get()).get("correct") as number[];
      await ref.update({ status: "reveal", revealedCorrectIndex: answers[index] });
      break;
    }
    case "next":
      if (index + 1 >= total) throw new HttpsError("failed-precondition", "That was the last question.");
      await ref.update({ status: "question", currentIndex: index + 1, questionStartedAt: FieldValue.serverTimestamp(), revealedCorrectIndex: null });
      break;
    case "end":
      await ref.update({ status: "finished" });
      await db.doc(`liveCodes/${session.get("code")}`).delete();
      await finishSession(sessionId);
      break;
    default:
      throw new HttpsError("invalid-argument", "Unknown action.");
  }
  return { ok: true };
});

/** Awards the podium trophy to the top 3 players with accounts. */
async function finishSession(sessionId: string) {
  const top = await db.collection(`liveSessions/${sessionId}/players`).orderBy("score", "desc").limit(3).get();
  await Promise.all(top.docs.filter((d) => !d.get("isGuest")).map((d) => awardTrophy(d.id, "top3")));
}

/** Records an answer. Faster correct answers score more (500-1000 points). */
export const submitLiveAnswer = onCall(async (req) => {
  const uid = requireAuth(req, true);
  const sessionId = str(req.data?.sessionId, "Session", 100);
  const questionIndex = Number(req.data?.questionIndex);
  const answerIndex = Number(req.data?.answerIndex);
  const ref = db.doc(`liveSessions/${sessionId}`);
  const playerRef = ref.collection("players").doc(uid);
  const answersRef = ref.collection("private").doc("answers");

  await db.runTransaction(async (tx) => {
    const [session, player, answers] = await Promise.all([tx.get(ref), tx.get(playerRef), tx.get(answersRef)]);
    if (!session.exists || !player.exists) throw new HttpsError("not-found", "You're not in this quiz.");
    if (session.get("status") !== "question" || session.get("currentIndex") !== questionIndex) {
      throw new HttpsError("failed-precondition", "Too late, this question is closed.");
    }
    if (player.get("lastAnsweredQuestion") === questionIndex) return; // already answered

    const seconds = session.get("secondsPerQuestion") as number;
    const started = session.get("questionStartedAt")?.toMillis?.() ?? Date.now();
    const elapsed = (Date.now() - started) / 1000;
    if (elapsed > seconds + 1) throw new HttpsError("failed-precondition", "Time's up!");

    const correct = (answers.get("correct") as number[])[questionIndex] === answerIndex;
    const points = correct ? Math.round(1000 * (1 - Math.min(elapsed / seconds, 1) / 2)) : 0;
    tx.update(playerRef, {
      lastAnswerIndex: answerIndex,
      lastAnsweredQuestion: questionIndex,
      score: FieldValue.increment(points),
      correct: FieldValue.increment(correct ? 1 : 0),
    });
  });
  return { ok: true };
});
