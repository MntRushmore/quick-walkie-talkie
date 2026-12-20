import { afterEach, describe, expect, it } from "vitest";
import { authed, connectWs, signInPhone, startTestServer, waitForMessage } from "./helpers.js";
import type { WalkieServer } from "../src/server.js";

let current: (WalkieServer & { baseUrl: string; wsUrl: string }) | null = null;

afterEach(async () => {
  await current?.close();
  current = null;
});

async function acceptPair(baseUrl: string) {
  const alice = await signInPhone(baseUrl, "+14155553001");
  const bob = await signInPhone(baseUrl, "+14155553002");
  const inviteRes = await authed(baseUrl, alice.token, "/invites", {
    method: "POST",
    body: JSON.stringify({ phone: "+14155553002" }),
  });
  const inviteId = ((await inviteRes.json()) as { invite: { id: string } }).invite.id;
  await authed(baseUrl, bob.token, `/invites/${inviteId}/accept`, { method: "POST" });
  return { alice, bob };
}

describe("websocket audio relay", () => {
  it("relays live hold-to-talk audio between accepted contacts", async () => {
    current = await startTestServer();
    const { alice, bob } = await acceptPair(current.baseUrl);
    const aliceWs = await connectWs(current.wsUrl, alice.token);
    const bobWs = await connectWs(current.wsUrl, bob.token);
    await waitForMessage(aliceWs, (message) => message.type === "welcome");
    await waitForMessage(bobWs, (message) => message.type === "welcome");

    const startPromise = waitForMessage(bobWs, (message) => message.type === "incoming_start");
    aliceWs.send(JSON.stringify({ type: "talk_start", toUserId: bob.user.id }));
    const start = await startPromise;
    expect(start.fromUserId).toBe(alice.user.id);

    const chunkPromise = waitForMessage(bobWs, (message) => message.type === "incoming_chunk");
    aliceWs.send(JSON.stringify({ type: "talk_chunk", toUserId: bob.user.id, seq: 1, data: "AAAA", mime: "audio/mp4" }));
    const chunk = await chunkPromise;
    expect(chunk.data).toBe("AAAA");

    const audio = Buffer.from("walkie-now-audio").toString("base64");
    const endPromise = waitForMessage(bobWs, (message) => message.type === "incoming_end");
    aliceWs.send(
      JSON.stringify({
        type: "talk_end",
        toUserId: bob.user.id,
        durationMs: 900,
        mime: "audio/mp4",
        audio,
      }),
    );
    const end = await endPromise;
    expect(end.audio).toBe(audio);
    expect(end.clipId).toBeTruthy();

    aliceWs.terminate();
    bobWs.terminate();
  });

  it("does not relay audio before an invite is accepted", async () => {
    current = await startTestServer();
    const alice = await signInPhone(current.baseUrl, "+14155553003");
    const bob = await signInPhone(current.baseUrl, "+14155553004");
    const aliceWs = await connectWs(current.wsUrl, alice.token);
    await waitForMessage(aliceWs, (message) => message.type === "welcome");

    const errorPromise = waitForMessage(aliceWs, (message) => message.type === "error");
    aliceWs.send(JSON.stringify({ type: "talk_start", toUserId: bob.user.id }));
    const error = await errorPromise;
    expect(String(error.message)).toMatch(/accept/i);
    aliceWs.terminate();
  });

  it("stores a short-TTL clip for offline playback", async () => {
    current = await startTestServer();
    const { alice, bob } = await acceptPair(current.baseUrl);
    const audio = Buffer.from("offline-clip").toString("base64");
    const uploaded = await authed(current.baseUrl, alice.token, "/clips", {
      method: "POST",
      body: JSON.stringify({ toUserId: bob.user.id, audio, mime: "audio/mp4", durationMs: 700 }),
    });
    expect(uploaded.status).toBe(201);
    const clipId = ((await uploaded.json()) as { clip: { id: string } }).clip.id;

    const inbox = (await (await authed(current.baseUrl, bob.token, "/clips/inbox")).json()) as {
      clips: { id: string }[];
    };
    expect(inbox.clips.map((clip) => clip.id)).toContain(clipId);

    const audioRes = await authed(current.baseUrl, bob.token, `/clips/${clipId}/audio`);
    expect(audioRes.status).toBe(200);
    expect(Buffer.from(await audioRes.arrayBuffer()).toString()).toBe("offline-clip");
  });
});
