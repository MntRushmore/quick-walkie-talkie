import { afterEach, describe, expect, it } from "vitest";
import { authed, googleToken, signInPhone, startTestServer } from "./helpers.js";
import type { WalkieServer } from "../src/server.js";

let current: (WalkieServer & { baseUrl: string }) | null = null;

afterEach(async () => {
  await current?.close();
  current = null;
});

async function acceptPair(baseUrl: string, a: string, b: string) {
  const alice = await signInPhone(baseUrl, a);
  const bob = await signInPhone(baseUrl, b);
  const inviteRes = await authed(baseUrl, alice.token, "/invites", {
    method: "POST",
    body: JSON.stringify({ phone: b }),
  });
  const inviteId = ((await inviteRes.json()) as { invite: { id: string } }).invite.id;
  await authed(baseUrl, bob.token, `/invites/${inviteId}/accept`, { method: "POST" });
  return { alice, bob };
}

describe("google sign-in, history, prefs, and clip receipts", () => {
  it("signs in with a verified Google identity token", async () => {
    current = await startTestServer();
    const identityToken = await googleToken("google-user-1");
    const response = await fetch(`${current.baseUrl}/auth/google`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ identityToken, fullName: "Grace Hopper" }),
    });
    expect(response.status).toBe(200);
    const body = (await response.json()) as { token: string; user: { displayName: string; hasGoogle: boolean; needsPhone: boolean } };
    expect(body.user.displayName).toBe("Grace Hopper");
    expect(body.user.hasGoogle).toBe(true);
    expect(body.user.needsPhone).toBe(true);
  });

  it("keeps clip history after playback and reports delivery receipts", async () => {
    current = await startTestServer();
    const { alice, bob } = await acceptPair(current.baseUrl, "+14155555001", "+14155555002");
    const audio = Buffer.from("history-clip").toString("base64");
    const uploaded = await authed(current.baseUrl, alice.token, "/clips", {
      method: "POST",
      body: JSON.stringify({ toUserId: bob.user.id, audio, mime: "audio/mp4", durationMs: 500, clientNonce: "nonce-1" }),
    });
    expect(uploaded.status).toBe(201);
    const clipId = ((await uploaded.json()) as { clip: { id: string } }).clip.id;

    const duplicate = await authed(current.baseUrl, alice.token, "/clips", {
      method: "POST",
      body: JSON.stringify({ toUserId: bob.user.id, audio, mime: "audio/mp4", durationMs: 500, clientNonce: "nonce-1" }),
    });
    expect(duplicate.status).toBe(200);
    expect(((await duplicate.json()) as { clip: { id: string } }).clip.id).toBe(clipId);

    const inbox = (await (await authed(current.baseUrl, bob.token, "/clips/inbox")).json()) as {
      clips: { id: string; deliveredAt: number | null }[];
    };
    expect(inbox.clips[0]?.id).toBe(clipId);
    expect(inbox.clips[0]?.deliveredAt).toBeTruthy();

    await authed(current.baseUrl, bob.token, `/clips/${clipId}/played`, { method: "POST" });
    const history = (await (await authed(current.baseUrl, bob.token, `/clips/history?withUserId=${alice.user.id}`)).json()) as {
      clips: { id: string; playedAt: number | null }[];
    };
    expect(history.clips.map((clip) => clip.id)).toContain(clipId);
    expect(history.clips[0]?.playedAt).toBeTruthy();
  });

  it("stores nickname, mute, and favorite prefs and unread counts", async () => {
    current = await startTestServer();
    const { alice, bob } = await acceptPair(current.baseUrl, "+14155555003", "+14155555004");
    const patched = await authed(current.baseUrl, bob.token, `/contacts/${alice.user.id}`, {
      method: "PATCH",
      body: JSON.stringify({ nickname: "Al", muted: true, favorite: true }),
    });
    expect(patched.status).toBe(200);
    const contact = ((await patched.json()) as { contact: { displayName: string; muted: boolean; favorite: boolean } }).contact;
    expect(contact.displayName).toBe("Al");
    expect(contact.muted).toBe(true);
    expect(contact.favorite).toBe(true);

    await authed(current.baseUrl, alice.token, "/clips", {
      method: "POST",
      body: JSON.stringify({
        toUserId: bob.user.id,
        audio: Buffer.from("unread").toString("base64"),
        mime: "audio/mp4",
        durationMs: 300,
      }),
    });
    const contacts = (await (await authed(current.baseUrl, bob.token, "/contacts")).json()) as {
      contacts: { unreadCount: number; muted: boolean }[];
    };
    expect(contacts.contacts[0]?.unreadCount).toBe(1);
    expect(contacts.contacts[0]?.muted).toBe(true);
  });
});
