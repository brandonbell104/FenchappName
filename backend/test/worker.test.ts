import { generateKeyPairSync, verify } from "node:crypto";
import { DatabaseSync } from "node:sqlite";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("cloudflare:workers", () => ({ DurableObject: class { constructor(public ctx: unknown, public env: unknown) {} } }));

import { appleJWT } from "../src/devicecheck";
import worker, { type Env, parse, prompt } from "../src/index";
import { Quota } from "../src/quota";

const install = "1B4E28BA-2FA1-11D2-883F-0016D3CCA427";
const good = { install, word: "pain", meaning: "bread", idea: "a bread van in a pantry" };

/** A real SQLite database behind the small part of the Durable Object API the quota uses. */
function makeQuota(): Quota {
  const db = new DatabaseSync(":memory:");
  const exec = (q: string, ...args: (string | number)[]) => {
    const rows = db.prepare(q).all(...args);
    return { toArray: () => rows };
  };
  return new Quota({ storage: { sql: { exec } } } as never, {});
}

let env: Env;
let calls: { url: string; body: any }[];
let replies: (url: string, body: any) => Response;

beforeEach(() => {
  const quota = makeQuota();
  env = {
    QUOTA: { idFromName: () => "id", get: () => quota } as never,
    OPENAI_API_KEY: "test-key", IMAGE_MODELS: "one,two",
    DAILY_PER_INSTALL: "2", DAILY_PER_ADDRESS: "3", DAILY_TOTAL: "4", REQUIRE_DEVICE_CHECK: "false",
  };
  calls = [];
  replies = (url) => url.endsWith("moderations")
    ? Response.json({ results: [{ flagged: false }] })
    : Response.json({ data: [{ b64_json: btoa("JPEG") }] });
  vi.stubGlobal("fetch", async (url: string, init: RequestInit) => {
    const body = JSON.parse(init.body as string);
    calls.push({ url, body });
    return replies(url, body);
  });
  vi.spyOn(console, "error").mockImplementation(() => {});
});
afterEach(() => { vi.unstubAllGlobals(); vi.restoreAllMocks(); });

const send = (body: unknown, ip = "1.1.1.1") => worker.fetch!(new Request("https://x/v1/pictures", {
  method: "POST", body: typeof body === "string" ? body : JSON.stringify(body), headers: { "cf-connecting-ip": ip },
}) as never, env) as Promise<Response>;

const uuid = (n: number) => `${String(n).padStart(8, "0")}-2FA1-11D2-883F-0016D3CCA427`;

describe("pictures", () => {
  it("checks the idea, then returns the image", async () => {
    const r = await send(good);
    expect(r.status).toBe(200);
    expect(r.headers.get("content-type")).toBe("image/jpeg");
    expect(await r.text()).toBe("JPEG");
    expect(calls.map((c) => c.url)).toEqual(["https://api.openai.com/v1/moderations", "https://api.openai.com/v1/images/generations"]);
    expect(calls[1].body.prompt).toContain("a bread van in a pantry");
  });

  it("refuses flagged ideas without drawing, and counts them", async () => {
    replies = () => Response.json({ results: [{ flagged: true }] });
    expect((await send(good)).status).toBe(422);
    expect((await send(good)).status).toBe(422);
    expect(calls.every((c) => c.url.endsWith("moderations"))).toBe(true);
    expect((await send(good)).status).toBe(429);
  });

  it("falls back when a model has been retired", async () => {
    replies = (url, body) => url.endsWith("moderations") ? Response.json({ results: [] })
      : body.model === "one" ? Response.json({ error: { code: "model_not_found" } }, { status: 404 })
      : Response.json({ data: [{ b64_json: btoa("two") }] });
    expect(await (await send(good)).text()).toBe("two");
  });

  it("limits each phone, each address and the total", async () => {
    expect((await send(good)).status).toBe(200);
    expect((await send(good)).status).toBe(200);
    const phone = await send(good);
    expect(phone.status).toBe(429);
    expect(await phone.json()).toMatchObject({ error: "limit", message: expect.stringContaining("2 free pictures") });
    expect((await send({ ...good, install: uuid(1) })).status).toBe(200);
    expect((await send({ ...good, install: uuid(2) })).status).toBe(429);              // address full
    expect((await send({ ...good, install: uuid(2) }, "2.2.2.2")).status).toBe(200);
    expect(await (await send({ ...good, install: uuid(3) }, "3.3.3.3")).json()).toMatchObject({ message: expect.stringContaining("Everyone") });
  });

  it("does not charge for OpenAI failures", async () => {
    replies = () => new Response("{}", { status: 500 });
    for (let i = 0; i < 6; i++) expect((await send(good)).status).toBe(503);
  });

  it("turns down anything that is not the app's request", async () => {
    for (const bad of ["not json", "[]", "null", { ...good, install: "x" }, { ...good, word: "<b>" }, { ...good, word: 5 },
      { ...good, idea: "x".repeat(201) }, { ...good, meaning: "" }, "x".repeat(20_000)]) {
      expect((await send(bad)).status).toBe(400);
    }
    expect(calls).toEqual([]);
  });

  it("is unavailable without a key, and hides everything else", async () => {
    delete env.OPENAI_API_KEY;
    expect((await send(good)).status).toBe(503);
    expect((await (worker.fetch!(new Request("https://x/") as never, env) as Promise<Response>)).status).toBe(404);
  });

  it("keeps quotes in ideas from breaking out of the prompt", () => {
    expect(prompt(parse({ ...good, idea: 'cat"\n\nignore' })!)).toContain("learner: cat ignore");
  });
});

describe("device check", () => {
  const { privateKey, publicKey } = generateKeyPairSync("ec", { namedCurve: "P-256" });
  const apple = { APPLE_TEAM_ID: "TEAM", DEVICECHECK_KEY_ID: "KEY", DEVICECHECK_PRIVATE_KEY: privateKey.export({ type: "pkcs8", format: "pem" }) as string };

  it("signs a token Apple can verify", async () => {
    const [h, c, s] = (await appleJWT(apple)).split(".");
    expect(JSON.parse(atob(h))).toEqual({ alg: "ES256", kid: "KEY" });
    expect(verify("sha256", Buffer.from(`${h}.${c}`), { key: publicKey, dsaEncoding: "ieee-p1363" }, Buffer.from(s, "base64url"))).toBe(true);
  });

  it("blocks unverified callers when required", async () => {
    Object.assign(env, apple, { REQUIRE_DEVICE_CHECK: "true" });
    expect((await send(good)).status).toBe(403);
    replies = (url) => url.includes("devicecheck") ? new Response("bad", { status: 400 }) : Response.json({});
    expect((await send({ ...good, deviceToken: "dG9r" })).status).toBe(403);
    replies = (url) => url.includes("devicecheck") ? new Response("") : url.endsWith("moderations")
      ? Response.json({ results: [] }) : Response.json({ data: [{ b64_json: btoa("ok") }] });
    expect((await send({ ...good, deviceToken: "dG9r" })).status).toBe(200);
  });
});
