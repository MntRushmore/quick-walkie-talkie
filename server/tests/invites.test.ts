import { afterEach, describe, expect, it } from "vitest";
import { authed, signInPhone, startTestServer } from "./helpers.js";
import type { WalkieServer } from "../src/server.js";

let current: (WalkieServer & { baseUrl: string }) | null = null;

afterEach(async () => {
  await current?.close();
  current = null;
});

describe("invites and contacts", () => {
  it("requires an explicit accept before contacts appear", async () => {
    current = await startTestServer();
    const alice = await signInPhone(current.baseUrl, "+14155551001");
    const bob = await signInPhone(current.baseUrl, "+14155551002");

    const inviteRes = await authed(current.baseUrl, alice.token, "/invites", {
      method: "POST",
      body: JSON.stringify({ phone: "4155551002" }),
    });
    expect(inviteRes.status).toBe(201);
    const inviteBody = (await inviteRes.json()) as { invite: { id: string } };

    const before = await authed(current.baseUrl, alice.token, "/contacts");
    expect(((await before.json()) as { contacts: unknown[] }).contacts).toHaveLength(0);

    const incoming = await authed(current.baseUrl, bob.token, "/invites");
    const incomingBody = (await incoming.json()) as { incoming: { id: string }[] };
    expect(incomingBody.incoming.map((item) => item.id)).toContain(inviteBody.invite.id);

    const accepted = await authed(current.baseUrl, bob.token, `/invites/${inviteBody.invite.id}/accept`, { method: "POST" });
    expect(accepted.status).toBe(200);

    const aliceContacts = (await (await authed(current.baseUrl, alice.token, "/contacts")).json()) as {
      contacts: { id: string }[];
    };
    const bobContacts = (await (await authed(current.baseUrl, bob.token, "/contacts")).json()) as {
      contacts: { id: string }[];
    };
    expect(aliceContacts.contacts.map((c) => c.id)).toContain(bob.user.id);
    expect(bobContacts.contacts.map((c) => c.id)).toContain(alice.user.id);
  });

  it("lets the recipient decline an invite", async () => {
    current = await startTestServer();
    const alice = await signInPhone(current.baseUrl, "+14155551003");
    const bob = await signInPhone(current.baseUrl, "+14155551004");
    const inviteRes = await authed(current.baseUrl, alice.token, "/invites", {
      method: "POST",
      body: JSON.stringify({ phone: "+14155551004" }),
    });
    const inviteId = ((await inviteRes.json()) as { invite: { id: string } }).invite.id;
    const declined = await authed(current.baseUrl, bob.token, `/invites/${inviteId}/decline`, { method: "POST" });
    expect(declined.status).toBe(200);
    const contacts = (await (await authed(current.baseUrl, alice.token, "/contacts")).json()) as { contacts: unknown[] };
    expect(contacts.contacts).toHaveLength(0);
  });

  it("blocks a contact and prevents a new invite", async () => {
    current = await startTestServer();
    const alice = await signInPhone(current.baseUrl, "+14155551005");
    const bob = await signInPhone(current.baseUrl, "+14155551006");
    const inviteRes = await authed(current.baseUrl, alice.token, "/invites", {
      method: "POST",
      body: JSON.stringify({ phone: "+14155551006" }),
    });
    const inviteId = ((await inviteRes.json()) as { invite: { id: string } }).invite.id;
    await authed(current.baseUrl, bob.token, `/invites/${inviteId}/accept`, { method: "POST" });

    const blocked = await authed(current.baseUrl, alice.token, `/contacts/${bob.user.id}/block`, { method: "POST" });
    expect(blocked.status).toBe(200);

    const contacts = (await (await authed(current.baseUrl, alice.token, "/contacts")).json()) as { contacts: unknown[] };
    expect(contacts.contacts).toHaveLength(0);

    const again = await authed(current.baseUrl, bob.token, "/invites", {
      method: "POST",
      body: JSON.stringify({ phone: "+14155551005" }),
    });
    expect(again.status).toBe(403);
  });

  it("attaches a pending invite when the recipient later signs up", async () => {
    current = await startTestServer();
    const alice = await signInPhone(current.baseUrl, "+14155551007");
    const inviteRes = await authed(current.baseUrl, alice.token, "/invites", {
      method: "POST",
      body: JSON.stringify({ phone: "+14155551008" }),
    });
    expect(inviteRes.status).toBe(201);

    const bob = await signInPhone(current.baseUrl, "+14155551008");
    const incoming = (await (await authed(current.baseUrl, bob.token, "/invites")).json()) as {
      incoming: { phone: string }[];
    };
    expect(incoming.incoming).toHaveLength(1);
  });

  it("removes an accepted contact", async () => {
    current = await startTestServer();
    const alice = await signInPhone(current.baseUrl, "+14155551009");
    const bob = await signInPhone(current.baseUrl, "+14155551010");
    const inviteRes = await authed(current.baseUrl, alice.token, "/invites", {
      method: "POST",
      body: JSON.stringify({ phone: "+14155551010" }),
    });
    const inviteId = ((await inviteRes.json()) as { invite: { id: string } }).invite.id;
    await authed(current.baseUrl, bob.token, `/invites/${inviteId}/accept`, { method: "POST" });

    const removed = await authed(current.baseUrl, alice.token, `/contacts/${bob.user.id}`, { method: "DELETE" });
    expect(removed.status).toBe(200);
    const contacts = (await (await authed(current.baseUrl, bob.token, "/contacts")).json()) as { contacts: unknown[] };
    expect(contacts.contacts).toHaveLength(0);
  });
});
