import { mkdtempSync, readdirSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { SignJWT } from "jose";
import { afterEach, describe, expect, it, vi } from "vitest";
import { createWalkieServer, type WalkieServer } from "../src/server.js";
import type { AppConfig } from "../src/config.js";
import { authed, signInPhone } from "./helpers.js";

type Started = WalkieServer & { baseUrl: string };
const started: Started[] = [];

async function start(dir: string, overrides: Partial<AppConfig> = {}): Promise<Started> {
  const server = createWalkieServer({
    port: 0,
    host: "127.0.0.1",
    dbPath: join(dir, "test.sqlite"),
    clipsDir: join(dir, "clips"),
    jwtSecret: "test-jwt-secret",
    otpPepper: "test-otp-pepper",
    devOtp: true,
    clipTtlMs: 60_000,
    firebaseAuthMode: "test",
    firebaseTestSecret: "test-firebase-secret",
    reviewPhone: "+15550100100",
    reviewOtp: "424242",
    ...overrides,
  });
  const port = await server.listen(0, "127.0.0.1");
  const result = { ...server, baseUrl: "http://127.0.0.1:" + port };
  started.push(result);
  return result;
}

afterEach(async () => {
  while (started.length) await started.pop()?.close();
  vi.restoreAllMocks();
});

function tempDir() {
  return mkdtempSync(join(tmpdir(), "qwt-persist-"));
}

async function makeFriends(baseUrl: string, a: string, b: string) {
  const alice = await signInPhone(baseUrl, a);
  const bob = await signInPhone(baseUrl, b);
  const inviteRes = await authed(baseUrl, alice.token, "/invites", { method: "POST", body: JSON.stringify({ phone: b }) });
  const inviteId = ((await inviteRes.json()) as { invite: { id: string } }).invite.id;
  const accepted = await authed(baseUrl, bob.token, "/invites/" + inviteId + "/accept", { method: "POST" });
  expect(accepted.status).toBe(200);
  return { alice, bob };
}

async function sendClip(baseUrl: string, token: string, toUserId: string, text: string) {
  const res = await authed(baseUrl, token, "/clips", {
    method: "POST",
    body: JSON.stringify({ toUserId, audio: Buffer.from(text).toString("base64"), mime: "audio/mp4", durationMs: 500 }),
  });
  expect(res.status).toBe(201);
  return ((await res.json()) as { clip: { id: string } }).clip.id;
}

async function firebaseToken(phone: string, provider = "phone") {
  return new SignJWT({ phone_number: phone, firebase: { sign_in_provider: provider } })
    .setProtectedHeader({ alg: "HS256" })
    .setSubject("firebase-uid-" + phone)
    .setIssuedAt()
    .setExpirationTime("10m")
    .sign(new TextEncoder().encode("test-firebase-secret"));
}

async function postJson(baseUrl: string, path: string, body: unknown, token?: string) {
  const headers: Record<string, string> = { "content-type": "application/json" };
  if (token) headers.authorization = "Bearer " + token;
  return fetch(baseUrl + path, { method: "POST", headers, body: JSON.stringify(body) });
}

describe("persistence across restarts", () => {
  it("keeps accounts, sessions, contacts, and conversation history after a restart", async () => {
    const dir = tempDir();
    const first = await start(dir);
    const { alice, bob } = await makeFriends(first.baseUrl, "+14155557001", "+14155557002");
    await authed(first.baseUrl, alice.token, "/contacts/" + bob.user.id, {
      method: "PATCH",
      body: JSON.stringify({ nickname: "Bobby", favorite: true }),
    });
    const clipId = await sendClip(first.baseUrl, alice.token, bob.user.id, "persisted-audio");
    await first.close();
    started.splice(started.indexOf(first), 1);

    const second = await start(dir);
    const me = await authed(second.baseUrl, alice.token, "/me");
    expect(me.status).toBe(200);
    expect(((await me.json()) as { user: { id: string } }).user.id).toBe(alice.user.id);

    const contacts = (await (await authed(second.baseUrl, alice.token, "/contacts")).json()) as {
      contacts: { id: string; nickname: string | null; favorite: boolean }[];
    };
    expect(contacts.contacts).toHaveLength(1);
    expect(contacts.contacts[0]).toMatchObject({ id: bob.user.id, nickname: "Bobby", favorite: true });

    const bobContacts = (await (await authed(second.baseUrl, bob.token, "/contacts")).json()) as { contacts: { id: string }[] };
    expect(bobContacts.contacts.map((c) => c.id)).toEqual([alice.user.id]);

    const history = (await (await authed(second.baseUrl, bob.token, "/clips/history?withUserId=" + alice.user.id)).json()) as {
      clips: { id: string; audioAvailable: boolean }[];
    };
    expect(history.clips.map((c) => c.id)).toEqual([clipId]);
    expect(history.clips[0].audioAvailable).toBe(true);

    const audio = await authed(second.baseUrl, bob.token, "/clips/" + clipId + "/audio");
    expect(audio.status).toBe(200);
    expect(Buffer.from(await audio.arrayBuffer()).toString()).toBe("persisted-audio");
  });

  it("stores clip audio in the database instead of the clips directory", async () => {
    const dir = tempDir();
    const server = await start(dir);
    const { alice, bob } = await makeFriends(server.baseUrl, "+14155557003", "+14155557004");
    const clipId = await sendClip(server.baseUrl, alice.token, bob.user.id, "db-audio-bytes");
    const stored = await server.db.getClipAudio(clipId);
    expect(stored && Buffer.from(stored).toString()).toBe("db-audio-bytes");
    expect(readdirSync(join(dir, "clips"))).toHaveLength(0);
  });

  it("keeps message history after the audio is dropped by TTL or the per-conversation cap", async () => {
    const dir = tempDir();
    const server = await start(dir, { conversationAudioCap: 2 });
    const { alice, bob } = await makeFriends(server.baseUrl, "+14155557005", "+14155557006");
    const ids: string[] = [];
    for (const text of ["one", "two", "three"]) {
      ids.push(await sendClip(server.baseUrl, alice.token, bob.user.id, text));
      await new Promise((resolve) => setTimeout(resolve, 5));
    }

    await server.db.dropAudioBeyondCap(2);
    expect(await server.db.getClipAudio(ids[0])).toBeNull();
    expect(await server.db.getClipAudio(ids[2])).not.toBeNull();

    await server.db.dropExpiredAudio(Date.now() + 120_000);
    for (const id of ids) expect(await server.db.getClipAudio(id)).toBeNull();

    const history = (await (await authed(server.baseUrl, bob.token, "/clips/history?withUserId=" + alice.user.id)).json()) as {
      clips: { id: string; audioAvailable: boolean }[];
    };
    expect(history.clips.map((c) => c.id).sort()).toEqual([...ids].sort());
    expect(history.clips.every((c) => c.audioAvailable === false)).toBe(true);

    const gone = await authed(server.baseUrl, bob.token, "/clips/" + ids[0] + "/audio");
    expect(gone.status).toBe(410);
  });
});

describe("Firebase phone sign-in (test mode)", () => {
  it("signs in with a verified Firebase phone token and returns the same account next time", async () => {
    const server = await start(tempDir());
    const token = await firebaseToken("+14155557101");
    const first = await postJson(server.baseUrl, "/auth/firebase", { idToken: token });
    expect(first.status).toBe(200);
    const a = (await first.json()) as { token: string; user: { id: string; phone: string } };
    expect(a.user.phone).toBe("+14155557101");

    const second = await postJson(server.baseUrl, "/auth/firebase", { idToken: await firebaseToken("+14155557101") });
    expect(((await second.json()) as { user: { id: string } }).user.id).toBe(a.user.id);

    // Same account as a phone-OTP sign-in with that number.
    const otp = await signInPhone(server.baseUrl, "+14155557101");
    expect(otp.user.id).toBe(a.user.id);
  });

  it("rejects a bad token, a missing token, and a non-phone provider", async () => {
    const server = await start(tempDir());
    expect((await postJson(server.baseUrl, "/auth/firebase", { idToken: "not-a-jwt" })).status).toBe(401);
    expect((await postJson(server.baseUrl, "/auth/firebase", {})).status).toBe(400);
    expect((await postJson(server.baseUrl, "/auth/firebase", { idToken: await firebaseToken("+14155557102", "google.com") })).status).toBe(401);
  });

  it("links a Firebase-verified phone to an existing account and refuses numbers linked elsewhere", async () => {
    const server = await start(tempDir());
    const owner = await signInPhone(server.baseUrl, "+14155557110");
    const other = await postJson(server.baseUrl, "/auth/google", {});
    expect(other.status).toBe(400);

    const linked = await postJson(server.baseUrl, "/auth/link-phone/firebase", { idToken: await firebaseToken("+14155557111") }, owner.token);
    expect(linked.status).toBe(200);
    expect(((await linked.json()) as { user: { phone: string } }).user.phone).toBe("+14155557111");

    const stranger = await signInPhone(server.baseUrl, "+14155557112");
    const conflict = await postJson(server.baseUrl, "/auth/link-phone/firebase", { idToken: await firebaseToken("+14155557111") }, stranger.token);
    expect(conflict.status).toBe(409);

    expect((await postJson(server.baseUrl, "/auth/link-phone/firebase", { idToken: await firebaseToken("+14155557113") })).status).toBe(401);
  });

  it("returns 503 when Firebase is not configured on the server", async () => {
    const server = await start(tempDir(), { firebaseAuthMode: "firebase", firebaseProjectId: "" });
    expect((await postJson(server.baseUrl, "/auth/firebase", { idToken: "x" })).status).toBe(503);
  });
});

describe("SMS OTP availability", () => {
  it("returns 503 instead of ok when no SMS provider can send the code", async () => {
    const server = await start(tempDir(), { devOtp: false });
    const res = await postJson(server.baseUrl, "/auth/otp/request", { phone: "+14155557201" });
    expect(res.status).toBe(503);
    expect((await res.json()) as object).toMatchObject({ smsUnavailable: true });
  });

  it("still lets the App Review demo number request and verify its fixed code without SMS", async () => {
    const server = await start(tempDir(), { devOtp: false });
    const res = await postJson(server.baseUrl, "/auth/otp/request", { phone: "+15550100100" });
    expect(res.status).toBe(200);
    const verify = await postJson(server.baseUrl, "/auth/otp/verify", { phone: "+15550100100", code: "424242" });
    expect(verify.status).toBe(200);
  });
});

describe("push notifications for new walkie-talkie messages", () => {
  it("logs a push attempt for the recipient right after a clip is stored", async () => {
    const server = await start(tempDir());
    const { alice, bob } = await makeFriends(server.baseUrl, "+14155557301", "+14155557302");
    await authed(server.baseUrl, bob.token, "/devices/push", { method: "POST", body: JSON.stringify({ token: "a".repeat(64), platform: "ios" }) });
    const log = vi.spyOn(console, "log").mockImplementation(() => undefined);
    await sendClip(server.baseUrl, alice.token, bob.user.id, "push-me");
    const lines = log.mock.calls.map((call) => call.join(" "));
    expect(lines.some((line) => line.includes("apns:dev") && line.includes(bob.user.id) && line.includes("sent you a walkie-talkie message"))).toBe(true);
  });

  it("does not push to a contact who muted the sender", async () => {
    const server = await start(tempDir());
    const { alice, bob } = await makeFriends(server.baseUrl, "+14155557303", "+14155557304");
    await authed(server.baseUrl, bob.token, "/devices/push", { method: "POST", body: JSON.stringify({ token: "a".repeat(64), platform: "ios" }) });
    await authed(server.baseUrl, bob.token, "/contacts/" + alice.user.id, { method: "PATCH", body: JSON.stringify({ muted: true }) });
    const log = vi.spyOn(console, "log").mockImplementation(() => undefined);
    await sendClip(server.baseUrl, alice.token, bob.user.id, "muted");
    expect(log.mock.calls.map((c) => c.join(" ")).some((line) => line.includes("apns:dev"))).toBe(false);
  });

  it("skips push for blocked users because the clip is rejected", async () => {
    const server = await start(tempDir());
    const { alice, bob } = await makeFriends(server.baseUrl, "+14155557305", "+14155557306");
    await authed(server.baseUrl, bob.token, "/devices/push", { method: "POST", body: JSON.stringify({ token: "a".repeat(64), platform: "ios" }) });
    const blocked = await authed(server.baseUrl, bob.token, "/contacts/" + alice.user.id + "/block", { method: "POST" });
    expect(blocked.status).toBe(200);
    const log = vi.spyOn(console, "log").mockImplementation(() => undefined);
    const res = await authed(server.baseUrl, alice.token, "/clips", {
      method: "POST",
      body: JSON.stringify({ toUserId: bob.user.id, audio: Buffer.from("blocked").toString("base64"), mime: "audio/mp4", durationMs: 300 }),
    });
    expect(res.status).toBe(403);
    expect(log.mock.calls.map((c) => c.join(" ")).some((line) => line.includes("apns:dev"))).toBe(false);
  });
});
