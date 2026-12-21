import { isGenuineDevice } from "./devicecheck";
import { Limits, Quota } from "./quota";

export { Quota };

export interface Env {
  QUOTA: DurableObjectNamespace<Quota>;
  OPENAI_API_KEY?: string;
  IMAGE_MODELS: string;
  DAILY_PER_INSTALL: string;
  DAILY_PER_ADDRESS: string;
  DAILY_TOTAL: string;
  REQUIRE_DEVICE_CHECK: string;
  APPLE_TEAM_ID?: string;
  DEVICECHECK_KEY_ID?: string;
  DEVICECHECK_PRIVATE_KEY?: string;
}

const MAX_BODY = 16_384;
const IDEA_LIMIT = 200;

type Failure = "bad_request" | "refused" | "limit" | "not_genuine" | "unavailable" | "not_found";
const STATUS: Record<Failure, number> = { bad_request: 400, refused: 422, limit: 429, not_genuine: 403, unavailable: 503, not_found: 404 };

function fail(error: Failure, message?: string): Response {
  return Response.json({ error, message }, { status: STATUS[error] });
}

export interface PictureRequest { install: string; word: string; meaning: string; idea: string; deviceToken?: string }

/** Accepts only short plain values of the shape the app sends. */
export function parse(body: unknown): PictureRequest | null {
  if (typeof body !== "object" || body === null) return null;
  const { install, word, meaning, idea, deviceToken } = body as Record<string, unknown>;
  if (typeof install !== "string" || !/^[0-9A-Fa-f-]{36}$/.test(install)) return null;
  if (typeof word !== "string" || !/^[\p{L}’' -]{1,40}$/u.test(word)) return null;
  if (typeof meaning !== "string" || meaning.length < 1 || meaning.length > 120) return null;
  if (typeof idea !== "string" || idea.length > IDEA_LIMIT) return null;
  if (deviceToken !== undefined && (typeof deviceToken !== "string" || deviceToken.length > 8192)) return null;
  return { install, word, meaning: clean(meaning), idea: clean(idea), deviceToken: deviceToken as string | undefined };
}

const clean = (s: string) => s.replace(/[\u0000-\u001f"]+/g, " ").trim();

export function prompt(r: PictureRequest): string {
  const scene = r.idea ? `Scene chosen by the learner: ${r.idea}` : "Show the meaning in one clear, funny, memorable scene.";
  return `A bright, friendly illustration for a vocabulary flashcard, suitable for all ages. It helps a learner remember that the ` +
    `French word "${r.word}" means "${r.meaning}". ${scene} One clear subject, simple background, no text, letters or numbers.`;
}

function openAI(env: Env, path: string, body: unknown): Promise<Response> {
  return fetch(`https://api.openai.com/v1/${path}`, {
    method: "POST",
    headers: { Authorization: `Bearer ${env.OPENAI_API_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}

async function isFlagged(env: Env, text: string): Promise<boolean> {
  const reply = await openAI(env, "moderations", { model: "omni-moderation-latest", input: text });
  if (!reply.ok) throw new Error(`moderation ${reply.status}`);
  const { results } = await reply.json<{ results: { flagged: boolean }[] }>();
  return results.some((r) => r.flagged);
}

async function draw(env: Env, r: PictureRequest): Promise<Uint8Array | "refused"> {
  for (const model of env.IMAGE_MODELS.split(",").map((m) => m.trim()).filter(Boolean)) {
    const reply = await openAI(env, "images/generations", {
      model, prompt: prompt(r), size: "1024x1024", quality: "low", output_format: "jpeg", n: 1,
    });
    if (reply.ok) {
      const { data } = await reply.json<{ data: { b64_json?: string }[] }>();
      if (!data[0]?.b64_json) throw new Error("no image in reply");
      return Uint8Array.from(atob(data[0].b64_json), (c) => c.charCodeAt(0));
    }
    const { error } = await reply.json<{ error?: { code?: string } }>().catch(() => ({ error: undefined }));
    const code = error?.code ?? "";
    if (/moderation|content_policy/.test(code)) return "refused";
    // Only a missing or closed model is worth trying the next one for.
    if (!code.includes("model") && reply.status !== 404 && reply.status !== 403) throw new Error(`image ${reply.status} ${code}`);
  }
  throw new Error("no image model available");
}

async function makePicture(request: Request, env: Env): Promise<Response> {
  if (!env.OPENAI_API_KEY) return fail("unavailable");
  const text = await request.text();
  if (text.length > MAX_BODY) return fail("bad_request");
  let body: unknown;
  try { body = JSON.parse(text); } catch { return fail("bad_request"); }
  const r = parse(body);
  if (!r) return fail("bad_request");

  if (env.REQUIRE_DEVICE_CHECK === "true" && !(await isGenuineDevice(env, r.deviceToken))) return fail("not_genuine");

  const limits: Limits = {
    [`install:${r.install.toLowerCase()}`]: Number(env.DAILY_PER_INSTALL),
    [`address:${request.headers.get("cf-connecting-ip") ?? "unknown"}`]: Number(env.DAILY_PER_ADDRESS),
    total: Number(env.DAILY_TOTAL),
  };
  const quota = env.QUOTA.get(env.QUOTA.idFromName("all"));
  const day = new Date().toISOString().slice(0, 10);
  const blockedBy = await quota.take(day, limits);
  if (blockedBy) {
    return fail("limit", blockedBy === "total"
      ? "Everyone’s free pictures for today are used up. Please try again tomorrow."
      : `That’s your ${env.DAILY_PER_INSTALL} free pictures for today. More tomorrow!`);
  }
  try {
    const image = r.idea && (await isFlagged(env, r.idea)) ? "refused" : await draw(env, r);
    if (image !== "refused") {
      return new Response(image, { headers: { "Content-Type": "image/jpeg", "Cache-Control": "no-store" } });
    }
    // Refusals still count, so that the filter cannot be probed for free.
    return fail("refused");
  } catch (e) {
    console.error("picture failed:", e instanceof Error ? e.message : "unknown");
    await quota.giveBack(day, Object.keys(limits));
    return fail("unavailable");
  }
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const { pathname } = new URL(request.url);
    if (request.method === "POST" && pathname === "/v1/pictures") return makePicture(request, env);
    if (request.method === "GET" && pathname === "/health") return Response.json({ ok: true, ready: Boolean(env.OPENAI_API_KEY) });
    return fail("not_found");
  },
} satisfies ExportedHandler<Env>;
