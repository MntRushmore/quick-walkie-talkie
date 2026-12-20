import { afterEach, describe, expect, it } from "vitest";
import { authed, signInPhone, startTestServer } from "./helpers.js";
import type { WalkieServer } from "../src/server.js";

let current: (WalkieServer & { baseUrl: string }) | null = null;

afterEach(async () => {
  await current?.close();
  current = null;
});

describe("account deletion", () => {
  it("deletes the account and invalidates the session", async () => {
    current = await startTestServer();
    const alice = await signInPhone(current.baseUrl, "+14155552001");
    const bob = await signInPhone(current.baseUrl, "+14155552002");
    const inviteRes = await authed(current.baseUrl, alice.token, "/invites", {
      method: "POST",
      body: JSON.stringify({ phone: "+14155552002" }),
    });
    const inviteId = ((await inviteRes.json()) as { invite: { id: string } }).invite.id;
    await authed(current.baseUrl, bob.token, `/invites/${inviteId}/accept`, { method: "POST" });

    const deleted = await authed(current.baseUrl, alice.token, "/me", { method: "DELETE" });
    expect(deleted.status).toBe(200);

    const me = await authed(current.baseUrl, alice.token, "/me");
    expect(me.status).toBe(401);

    const bobContacts = (await (await authed(current.baseUrl, bob.token, "/contacts")).json()) as { contacts: unknown[] };
    expect(bobContacts.contacts).toHaveLength(0);

    const again = await signInPhone(current.baseUrl, "+14155552001");
    expect(again.user.id).not.toBe(alice.user.id);
  });
});
