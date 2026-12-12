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

