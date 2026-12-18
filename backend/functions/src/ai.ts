// AI features powered by Claude (Anthropic API).
//  - generateStudyMaterial: summary / flashcards / quiz from uploaded files
//  - chatWithAssistant: study assistant that answers from the user's files
// The API key is a Firebase secret (ANTHROPIC_API_KEY); the app never sees it.
// Sprint 7 (AI generation), Sprint 9 (AI chat)

import { onCall, HttpsError } from "firebase-functions/v2/https";
import { defineSecret } from "firebase-functions/params";
import Anthropic from "@anthropic-ai/sdk";
import mammoth from "mammoth";
import JSZip from "jszip";
import { db, bucket, FieldValue, requireAuth, str, awardTrophy } from "./util";

const ANTHROPIC_API_KEY = defineSecret("ANTHROPIC_API_KEY");
const MODEL = "claude-opus-5-5";
const MAX_SOURCE_BYTES = 30 * 1024 * 1024; // stay under the 32 MB request limit

// ---------------------------------------------------------------------------
// Turning uploaded files into Claude content blocks
// ---------------------------------------------------------------------------

type Block = Anthropic.Beta.BetaContentBlockParam;

/** Pulls the text out of a PowerPoint file (each slide's <a:t> runs). */
async function pptxText(data: Buffer): Promise<string> {
  const zip = await JSZip.loadAsync(data);
  const slides = Object.keys(zip.files)
    .filter((name) => /^ppt\/slides\/slide\d+\.xml$/.test(name))
    .sort((a, b) => Number(a.match(/\d+/)![0]) - Number(b.match(/\d+/)![0]));
  const parts: string[] = [];
  for (const [i, name] of slides.entries()) {
    const xml = await zip.files[name].async("string");
    const text = [...xml.matchAll(/<a:t>([^<]*)<\/a:t>/g)].map((m) => m[1]).join(" ");
    parts.push(`Slide ${i + 1}: ${text}`);
  }
  return parts.join("\n");
}

/** Loads the user's materials from Storage and converts each to a content block. */
async function materialBlocks(uid: string, materialIds: string[]): Promise<{ blocks: Block[]; names: string[] }> {
  const blocks: Block[] = [];
  const names: string[] = [];
  let total = 0;
  for (const id of materialIds.slice(0, 10)) {
    const snap = await db.doc(`users/${uid}/materials/${id}`).get();
    if (!snap.exists) throw new HttpsError("not-found", "One of the selected files no longer exists.");
    const { name, storagePath, contentType, kind } = snap.data()!;
    // The app writes storagePath, so make sure it points to this user's own folder.
    if (typeof storagePath !== "string" || !storagePath.startsWith(`users/${uid}/`)) {
      throw new HttpsError("permission-denied", "You can only use your own files.");
    }
    const [data] = await bucket().file(storagePath).download();
    total += data.length;
    if (total > MAX_SOURCE_BYTES) throw new HttpsError("invalid-argument", "The selected files are too large together. Pick fewer files.");
    names.push(name);

    const title = { type: "text", text: `--- File: ${name} ---` } as const;
    if (kind === "pdf") {
      blocks.push(title, { type: "document", title: name, source: { type: "base64", media_type: "application/pdf", data: data.toString("base64") } });
    } else if (kind === "image") {
      const media = (contentType === "image/png" ? "image/png" : "image/jpeg") as "image/png" | "image/jpeg";
      blocks.push(title, { type: "image", source: { type: "base64", media_type: media, data: data.toString("base64") } });
    } else if (name.toLowerCase().endsWith(".docx")) {
      const { value } = await mammoth.extractRawText({ buffer: data });
      blocks.push(title, { type: "text", text: value });
    } else if (name.toLowerCase().endsWith(".pptx")) {
      blocks.push(title, { type: "text", text: await pptxText(data) });
    } else if (kind === "text") {
      blocks.push(title, { type: "text", text: data.toString("utf8") });
    } else {
      throw new HttpsError("invalid-argument", `${name}: this file type isn't supported yet. Export it as PDF and upload again.`);
    }
  }
  return { blocks, names };
}

// ---------------------------------------------------------------------------
// Structured output schemas (Claude's reply is guaranteed to match)
// ---------------------------------------------------------------------------

const summarySchema = {
  type: "object", additionalProperties: false, required: ["title", "sections"],
  properties: {
    title: { type: "string" },
    sections: {
      type: "array",
      items: { type: "object", additionalProperties: false, required: ["heading", "body"],
        properties: { heading: { type: "string" }, body: { type: "string" } } },
    },
  },
};

const flashcardSchema = {
  type: "object", additionalProperties: false, required: ["title", "cards"],
  properties: {
    title: { type: "string" },
    cards: {
      type: "array",
      items: { type: "object", additionalProperties: false, required: ["front", "back"],
        properties: { front: { type: "string" }, back: { type: "string" } } },
    },
  },
};

const quizSchema = {
  type: "object", additionalProperties: false, required: ["title", "questions"],
  properties: {
    title: { type: "string" },
    questions: {
      type: "array",
      items: {
        type: "object", additionalProperties: false, required: ["prompt", "options", "correctIndex", "explanation"],
        properties: {
          prompt: { type: "string" },
          options: { type: "array", items: { type: "string" } },
          correctIndex: { type: "integer" },
          explanation: { type: "string" },
        },
      },
    },
  },
};

const SYSTEM = `You are Study Nova, a study assistant for university students in Bahrain.
You turn the student's own course files into accurate study material.
Only use facts that appear in the provided files. If the files don't cover something, leave it out rather than guessing.
Write clearly for a student revising for an exam. Use simple English.`;

function instructions(type: string, count: number, difficulty: string, title?: string) {
  const name = title ? `Use the title "${title}".` : "Give it a short, specific title.";
  switch (type) {
    case "summary":
      return `Write study notes summarising the files above. ${name}
Use 4-8 sections. Good section headings are things like "Key ideas", "Important terms", "How it works", "Common mistakes", "Exam tips".
Section bodies may use Markdown bullet points and **bold** for key terms. Difficulty level: ${difficulty}.`;
    case "flashcards":
      return `Create exactly ${count} flashcards from the files above. ${name}
Front: a short question or term. Back: a concise answer (one to three sentences). Difficulty: ${difficulty}. No duplicates.`;
    default:
      return `Create exactly ${count} multiple-choice questions from the files above. ${name}
Each question has exactly 4 options, one correct answer (correctIndex is 0-3), and a one or two sentence explanation of why it's right.
Vary which position the correct answer is in. Make wrong options plausible. Difficulty: ${difficulty}.`;
  }
}

/** Calls Claude with streaming (long outputs) and returns the parsed JSON. */
async function callClaude(client: Anthropic, content: Block[], schema: object): Promise<any> {
  const stream = client.beta.messages.stream({
    model: MODEL,
    max_tokens: 64000,
    system: SYSTEM,
    output_config: { effort: "medium", format: { type: "json_schema", schema } },
    // If a safety classifier declines, the API retries on a fallback model automatically.
    betas: ["server-side-fallback-2026-07-01"],
    fallbacks: "default",
    messages: [{ role: "user", content }],
  } as any);
  const message = await stream.finalMessage();
  if (message.stop_reason === "refusal") {
    throw new HttpsError("failed-precondition", "The AI couldn't process these files. Try different material.");
  }
  if (message.stop_reason === "max_tokens") {
    throw new HttpsError("resource-exhausted", "That was too much to generate at once. Try fewer questions or files.");
  }
  const text = message.content.find((b) => b.type === "text");
  if (!text || text.type !== "text") throw new HttpsError("internal", "The AI returned an empty answer. Please try again.");
  return JSON.parse(text.text);
}

function friendlyAIError(error: unknown): never {
  if (error instanceof HttpsError) throw error;
  if (error instanceof Anthropic.RateLimitError) throw new HttpsError("resource-exhausted", "The AI is busy right now. Try again in a minute.");
  if (error instanceof Anthropic.BadRequestError) throw new HttpsError("invalid-argument", "These files couldn't be read by the AI. Try a PDF instead.");
  if (error instanceof Anthropic.APIError) throw new HttpsError("unavailable", "The AI service is unavailable. Please try again.");
  throw new HttpsError("internal", "Something went wrong while generating. Please try again.");
}

// ---------------------------------------------------------------------------
// Callable: generateStudyMaterial
// ---------------------------------------------------------------------------

export const generateStudyMaterial = onCall(
  { secrets: [ANTHROPIC_API_KEY], timeoutSeconds: 300, memory: "1GiB" },
  async (req) => {
    const uid = requireAuth(req);
    const type = req.data?.type as string;
    if (!["summary", "flashcards", "quiz"].includes(type)) throw new HttpsError("invalid-argument", "Choose summary, flashcards or quiz.");
    const ids: string[] = Array.isArray(req.data?.materialIds) ? req.data.materialIds : [];
    if (ids.length === 0) throw new HttpsError("invalid-argument", "Select at least one file.");
    const count = Math.min(30, Math.max(1, Number(req.data?.count) || 10));
    const difficulty = ["easy", "medium", "hard"].includes(req.data?.difficulty) ? req.data.difficulty : "medium";
    const title = typeof req.data?.title === "string" && req.data.title.trim() ? req.data.title.trim().slice(0, 80) : undefined;

    const { blocks, names } = await materialBlocks(uid, ids);
    const client = new Anthropic({ apiKey: ANTHROPIC_API_KEY.value() });
    const schema = type === "summary" ? summarySchema : type === "flashcards" ? flashcardSchema : quizSchema;

    let result: any;
    try {
      result = await callClaude(client, [...blocks, { type: "text", text: instructions(type, count, difficulty, title) }], schema);
    } catch (error) {
      friendlyAIError(error);
    }

    const doc: Record<string, unknown> = {
      ownerId: uid,
      title: title ?? String(result.title ?? "Study material").slice(0, 80),
      type, difficulty,
      sourceMaterialIds: ids,
      sourceNames: names,
      createdAt: FieldValue.serverTimestamp(),
    };
    if (type === "summary") doc.summary = result.sections;
    if (type === "flashcards") doc.flashcards = result.cards.map((c: any, i: number) => ({ id: `c${i}`, ...c }));
    if (type === "quiz") {
      doc.questions = result.questions
        .filter((q: any) => Array.isArray(q.options) && q.options.length === 4 && q.correctIndex >= 0 && q.correctIndex < 4)
        .map((q: any, i: number) => ({ id: `q${i}`, ...q }));
    }
    const ref = await db.collection(`users/${uid}/generated`).add(doc);

    const generatedCount = (await db.collection(`users/${uid}/generated`).count().get()).data().count;
    if (generatedCount >= 5) await awardTrophy(uid, "creator");
    return { id: ref.id };
  });

// ---------------------------------------------------------------------------
// Callable: chatWithAssistant
// ---------------------------------------------------------------------------

const CHAT_SYSTEM = `You are Study Nova AI, a friendly tutor inside a study app for university students.
When the student has attached course files, answer from those files first and say which file the answer comes from.
If the files don't contain the answer, say so briefly, then answer from general knowledge and make clear it isn't from their material.
Keep answers short and clear: a few sentences or a short bulleted list. Use Markdown for **bold** and lists.
Help the student learn: explain the idea, give a small example, and offer a follow-up (like a quick question to test them).
Do not write the student's graded assignments for them; guide them instead.`;

export const chatWithAssistant = onCall(
  { secrets: [ANTHROPIC_API_KEY], timeoutSeconds: 120, memory: "1GiB" },
  async (req) => {
    const uid = requireAuth(req);
    const message = str(req.data?.message, "Message", 4000);
    const materialIds: string[] = Array.isArray(req.data?.materialIds) ? req.data.materialIds.slice(0, 5) : [];
    let chatId: string | undefined = typeof req.data?.chatId === "string" ? req.data.chatId : undefined;

    const chats = db.collection(`users/${uid}/chats`);
    const chatRef = chatId ? chats.doc(chatId) : chats.doc();
    chatId = chatRef.id;

    const chatSnap = await chatRef.get();
    const attached: string[] = materialIds.length ? materialIds : (chatSnap.get("materialIds") ?? []);

    // Previous turns (last 20) so the assistant remembers the conversation.
    const history = chatSnap.exists
      ? (await chatRef.collection("messages").orderBy("createdAt", "desc").limit(20).get()).docs.reverse()
      : [];
    const messages: Anthropic.Beta.BetaMessageParam[] = history.map((d) => ({
      role: d.get("role") as "user" | "assistant",
      content: d.get("text") as string,
    }));

    // Attached files go in the newest user turn, marked for prompt caching
    // so follow-up questions about the same files are faster and cheaper.
    const content: Block[] = [];
    if (attached.length) {
      const { blocks } = await materialBlocks(uid, attached);
      content.push(...blocks);
      const last = content[content.length - 1] as any;
      last.cache_control = { type: "ephemeral" };
    }
    content.push({ type: "text", text: message });
    messages.push({ role: "user", content });

    let reply = "";
    try {
      const client = new Anthropic({ apiKey: ANTHROPIC_API_KEY.value() });
      const stream = client.beta.messages.stream({
        model: MODEL,
        max_tokens: 16000,
        system: CHAT_SYSTEM,
        output_config: { effort: "low" },
        betas: ["server-side-fallback-2026-07-01"],
        fallbacks: "default",
        messages,
      } as any);
      const response = await stream.finalMessage();
      if (response.stop_reason === "refusal") {
        reply = "Sorry, I can't help with that one. Try asking about your course material.";
      } else {
        reply = response.content.filter((b) => b.type === "text").map((b: any) => b.text).join("\n").trim();
      }
    } catch (error) {
      friendlyAIError(error);
    }

    const title = chatSnap.get("title") ?? (message.length > 40 ? `${message.slice(0, 40)}…` : message);
    const batch = db.batch();
    batch.set(chatRef, {
      title, materialIds: attached,
      lastMessage: reply.slice(0, 140),
      updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true });
    const now = Date.now();
    batch.set(chatRef.collection("messages").doc(), { role: "user", text: message, createdAt: new Date(now) });
    batch.set(chatRef.collection("messages").doc(), { role: "assistant", text: reply, createdAt: new Date(now + 1) });
    await batch.commit();

    return { chatId, reply, title };
  });

export const deleteChat = onCall(async (req) => {
  const uid = requireAuth(req);
  const chatId = str(req.data?.chatId, "Chat", 100);
  await db.recursiveDelete(db.doc(`users/${uid}/chats/${chatId}`));
  return { ok: true };
});
