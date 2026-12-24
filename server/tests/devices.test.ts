import { afterEach, describe, expect, it } from "vitest";
import { IOS_APNS_TOPIC, WATCHOS_APNS_TOPIC } from "../src/config.js";
import { apnsTopicForPlatform, normalizePlatform } from "../src/push.js";
import { authed, signInPhone, startTestServer } from "./helpers.js";
import type { WalkieServer } from "../src/server.js";

let current: (WalkieServer & { baseUrl: string }) | null = null;

afterEach(async () => {
  await current?.close();
  current = null;
});

const APPLE_TOKEN = "a".repeat(64);
const WATCH_TOKEN = "b".repeat(64);
const IPAD_TOKEN = "c".repeat(64);
const ANDROID_TOKEN = "fcmToken_example:APA91bH-android-device-token-value";

describe("multi-platform device tokens", () => {
  it("registers ios, ipados, watchos, and android tokens for one user", async () => {
    current = await startTestServer();
    const session = await signInPhone(current.baseUrl, "+14155554001");

    for (const [token, platform] of [
      [APPLE_TOKEN, "ios"],
      [IPAD_TOKEN, "ipados"],
      [WATCH_TOKEN, "watchos"],
      [ANDROID_TOKEN, "android"],
    ] as const) {
      const response = await authed(current.baseUrl, session.token, "/devices/push", {
        method: "POST",
        body: JSON.stringify({ token, platform }),
      });
      expect(response.status).toBe(200);
      expect(await response.json()).toEqual({ ok: true, platform });
    }

    const devices = await current.db.listDevices(session.user.id);
    expect(devices.map((device) => device.platform).sort()).toEqual(["android", "ios", "ipados", "watchos"]);
    expect(devices.find((device) => device.platform === "android")?.apns_token).toBe(ANDROID_TOKEN);
  });

  it("keeps legacy Watch clients working when platform is omitted", async () => {
    current = await startTestServer();
    const session = await signInPhone(current.baseUrl, "+14155554002");
    const response = await authed(current.baseUrl, session.token, "/devices/apns", {
      method: "POST",
      body: JSON.stringify({ token: WATCH_TOKEN }),
    });
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ ok: true, platform: "watchos" });
    expect(await current.db.listDevices(session.user.id)).toEqual([
      expect.objectContaining({ apns_token: WATCH_TOKEN, platform: "watchos" }),
    ]);
  });

  it("rejects an unknown platform and an invalid android token", async () => {
    current = await startTestServer();
    const session = await signInPhone(current.baseUrl, "+14155554003");
    const badPlatform = await authed(current.baseUrl, session.token, "/devices/push", {
      method: "POST",
      body: JSON.stringify({ token: APPLE_TOKEN, platform: "windows" }),
    });
    expect(badPlatform.status).toBe(400);

    const badAndroid = await authed(current.baseUrl, session.token, "/devices/push", {
      method: "POST",
      body: JSON.stringify({ token: "short", platform: "android" }),
    });
    expect(badAndroid.status).toBe(400);
  });

  it("routes APNs topics by platform", () => {
    expect(normalizePlatform("ios")).toBe("ios");
    expect(normalizePlatform("ipad")).toBe("ipados");
    expect(normalizePlatform(undefined)).toBe("watchos");
    expect(apnsTopicForPlatform("ios")).toBe(IOS_APNS_TOPIC);
    expect(apnsTopicForPlatform("ipados")).toBe(IOS_APNS_TOPIC);
    expect(apnsTopicForPlatform("watchos")).toBe(WATCHOS_APNS_TOPIC);
    expect(IOS_APNS_TOPIC).toBe("com.rushilchopra.quickwalkietalkie");
    expect(WATCHOS_APNS_TOPIC).toBe("com.rushilchopra.quickwalkietalkie.watchkitapp");
  });

  it("accepts M4A and AAC clip uploads and serves audio/mp4", async () => {
    current = await startTestServer();
    const alice = await signInPhone(current.baseUrl, "+14155554004");
    const bob = await signInPhone(current.baseUrl, "+14155554005");
    const inviteRes = await authed(current.baseUrl, alice.token, "/invites", {
      method: "POST",
      body: JSON.stringify({ phone: "+14155554005" }),
    });
    const inviteId = ((await inviteRes.json()) as { invite: { id: string } }).invite.id;
    await authed(current.baseUrl, bob.token, `/invites/${inviteId}/accept`, { method: "POST" });

    const audio = Buffer.from("m4a-aac-clip").toString("base64");
    const uploaded = await authed(current.baseUrl, alice.token, "/clips", {
      method: "POST",
      body: JSON.stringify({ toUserId: bob.user.id, audio, mime: "audio/m4a", durationMs: 640 }),
    });
    expect(uploaded.status).toBe(201);
    const clip = ((await uploaded.json()) as { clip: { id: string; mime: string } }).clip;
    expect(clip.mime).toBe("audio/mp4");

    const audioRes = await authed(current.baseUrl, bob.token, `/clips/${clip.id}/audio`);
    expect(audioRes.status).toBe(200);
    expect(audioRes.headers.get("content-type")).toMatch(/audio\/mp4/);
    expect(Buffer.from(await audioRes.arrayBuffer()).toString()).toBe("m4a-aac-clip");

    const aac = await authed(current.baseUrl, alice.token, "/clips", {
      method: "POST",
      body: JSON.stringify({ toUserId: bob.user.id, audio, mime: "audio/aac", durationMs: 500 }),
    });
    expect(aac.status).toBe(201);
  });

  it("does not fail clip delivery when FCM is unconfigured", async () => {
    current = await startTestServer();
    const alice = await signInPhone(current.baseUrl, "+14155554006");
    const bob = await signInPhone(current.baseUrl, "+14155554007");
    const inviteRes = await authed(current.baseUrl, alice.token, "/invites", {
      method: "POST",
      body: JSON.stringify({ phone: "+14155554007" }),
    });
    const inviteId = ((await inviteRes.json()) as { invite: { id: string } }).invite.id;
    await authed(current.baseUrl, bob.token, `/invites/${inviteId}/accept`, { method: "POST" });
    const registered = await authed(current.baseUrl, bob.token, "/devices/push", {
      method: "POST",
      body: JSON.stringify({ token: ANDROID_TOKEN, platform: "android" }),
    });
    expect(registered.status).toBe(200);

    const uploaded = await authed(current.baseUrl, alice.token, "/clips", {
      method: "POST",
      body: JSON.stringify({
        toUserId: bob.user.id,
        audio: Buffer.from("android-fallback").toString("base64"),
        mime: "audio/mp4",
        durationMs: 400,
      }),
    });
    expect(uploaded.status).toBe(201);
  });
});
