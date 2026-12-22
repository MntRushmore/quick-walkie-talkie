import { afterEach, describe, expect, it } from "vitest";
import { appleToken, authed, requestOtp, signInPhone, startTestServer } from "./helpers.js";
import type { WalkieServer } from "../src/server.js";

let current: (WalkieServer & { baseUrl: string }) | null = null;

afterEach(async () => {
  await current?.close();
  current = null;
});

describe("auth", () => {
  it("issues a session after phone OTP verification", async () => {
    current = await startTestServer();
    const session = await signInPhone(current.baseUrl, "4155550101");
    expect(session.token).toBeTruthy();
    expect(session.user.phone).toBe("+14155550101");

    const me = await authed(current.baseUrl, session.token, "/me");
    expect(me.status).toBe(200);
    const body = (await me.json()) as { user: { id: string } };
    expect(body.user.id).toBe(session.user.id);
  });

  it("rejects an invalid OTP", async () => {
    current = await startTestServer();
    await requestOtp(current.baseUrl, "+14155550102");
    const response = await fetch(`${current.baseUrl}/auth/otp/verify`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ phone: "+14155550102", code: "000000" }),
    });
    expect(response.status).toBe(401);
  });

  it("signs in with a verified Apple identity token and can link a phone", async () => {
    current = await startTestServer();
    const identityToken = await appleToken("apple-user-1");
    const apple = await fetch(`${current.baseUrl}/auth/apple`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ identityToken, fullName: "Ada Watch" }),
    });
    expect(apple.status).toBe(200);
    const appleBody = (await apple.json()) as { token: string; user: { displayName: string; needsPhone: boolean } };
    expect(appleBody.user.displayName).toBe("Ada Watch");
    expect(appleBody.user.needsPhone).toBe(true);

    const code = await requestOtp(current.baseUrl, "+14155550103");
    const linked = await authed(current.baseUrl, appleBody.token, "/auth/link-phone/verify", {
      method: "POST",
      body: JSON.stringify({ phone: "+14155550103", code }),
    });
    expect(linked.status).toBe(200);
    const linkedBody = (await linked.json()) as { user: { phone: string; needsPhone: boolean } };
    expect(linkedBody.user.phone).toBe("+14155550103");
    expect(linkedBody.user.needsPhone).toBe(false);
  });

  it("accepts a Sign in with Apple token issued to the Watch app bundle id", async () => {
    current = await startTestServer();
    const identityToken = await appleToken("apple-watch-user", "com.rushilchopra.quickwalkietalkie.watchkitapp");
    const apple = await fetch(`${current.baseUrl}/auth/apple`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ identityToken, fullName: "Wrist User" }),
    });
    expect(apple.status).toBe(200);
  });

  it("serves privacy, support, and health pages", async () => {
    current = await startTestServer();
    const privacy = await fetch(`${current.baseUrl}/privacy`);
    const support = await fetch(`${current.baseUrl}/support`);
    const health = await fetch(`${current.baseUrl}/health`);
    expect(privacy.status).toBe(200);
    expect(await privacy.text()).toContain("Quick Walkie Talkie Privacy Policy");
    expect(support.status).toBe(200);
    expect(await support.text()).toContain("Quick Walkie Talkie Support");
    expect(health.status).toBe(200);
    expect(await health.json()).toMatchObject({ ok: true, name: "Quick Walkie Talkie" });
  });
});
