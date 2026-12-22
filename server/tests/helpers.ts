import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { SignJWT } from "jose";
import WebSocket from "ws";
import { createWalkieServer, type WalkieServer } from "../src/server.js";

export async function startTestServer(): Promise<WalkieServer & { baseUrl: string; wsUrl: string }> {
  const dir = mkdtempSync(join(tmpdir(), "quickwalkietalkie-"));
  const server = createWalkieServer({
    port: 0,
    host: "127.0.0.1",
    dbPath: join(dir, "test.sqlite"),
    clipsDir: join(dir, "clips"),
    jwtSecret: "test-jwt-secret",
    otpPepper: "test-otp-pepper",
    appleAuthMode: "test",
    appleTestSecret: "test-apple-secret",
    appleClientId: "com.rushilchopra.quickwalkietalkie",
    googleAuthMode: "test",
    googleTestSecret: "test-google-secret",
    googleClientIds: ["google-test-client"],
    devOtp: true,
    clipTtlMs: 60_000,
  });
  const port = await server.listen(0, "127.0.0.1");
  return {
    ...server,
    baseUrl: `http://127.0.0.1:${port}`,
    wsUrl: `ws://127.0.0.1:${port}/ws`,
  };
}

export async function requestOtp(baseUrl: string, phone: string): Promise<string> {
  const response = await fetch(`${baseUrl}/auth/otp/request`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ phone }),
  });
  const body = (await response.json()) as { devCode?: string; error?: string };
  if (!response.ok || !body.devCode) {
    throw new Error(body.error ?? "OTP request failed");
  }
  return body.devCode;
}

export async function signInPhone(baseUrl: string, phone: string): Promise<{ token: string; user: { id: string; displayName: string; phone: string | null } }> {
  const code = await requestOtp(baseUrl, phone);
  const response = await fetch(`${baseUrl}/auth/otp/verify`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ phone, code }),
  });
  const body = (await response.json()) as { token: string; user: { id: string; displayName: string; phone: string | null }; error?: string };
  if (!response.ok) throw new Error(body.error ?? "OTP verify failed");
  return body;
}

export async function appleToken(sub: string, audience = "com.rushilchopra.quickwalkietalkie"): Promise<string> {
  const secret = new TextEncoder().encode("test-apple-secret");
  return new SignJWT({ sub })
    .setProtectedHeader({ alg: "HS256" })
    .setIssuer("https://appleid.apple.com")
    .setAudience(audience)
    .setExpirationTime("10m")
    .sign(secret);
}

export async function googleToken(sub: string, audience = "google-test-client"): Promise<string> {
  const secret = new TextEncoder().encode("test-google-secret");
  return new SignJWT({ sub, name: "Google User" })
    .setProtectedHeader({ alg: "HS256" })
    .setIssuer("https://accounts.google.com")
    .setAudience(audience)
    .setExpirationTime("10m")
    .sign(secret);
}

export async function authed(baseUrl: string, token: string, path: string, init: RequestInit = {}) {
  const headers = new Headers(init.headers);
  headers.set("authorization", `Bearer ${token}`);
  if (init.body && !headers.has("content-type")) headers.set("content-type", "application/json");
  return fetch(`${baseUrl}${path}`, { ...init, headers });
}

type InboxSocket = WebSocket & { inbox: Record<string, unknown>[] };

export function connectWs(wsUrl: string, token: string): Promise<InboxSocket> {
  return new Promise((resolve, reject) => {
    const socket = new WebSocket(`${wsUrl}?token=${encodeURIComponent(token)}`) as InboxSocket;
    socket.inbox = [];
    socket.on("message", (raw) => {
      socket.inbox.push(JSON.parse(String(raw)) as Record<string, unknown>);
    });
    socket.once("open", () => resolve(socket));
    socket.once("error", reject);
    socket.once("unexpected-response", (_req, res) => reject(new Error(`WS ${res.statusCode}`)));
  });
}

export function waitForMessage(
  socket: InboxSocket,
  predicate: (message: Record<string, unknown>) => boolean,
  timeoutMs = 4000,
): Promise<Record<string, unknown>> {
  return new Promise((resolve, reject) => {
    const started = Date.now();
    const tick = () => {
      const index = socket.inbox.findIndex(predicate);
      if (index >= 0) {
        const [message] = socket.inbox.splice(index, 1);
        resolve(message);
        return;
      }
      if (Date.now() - started > timeoutMs) {
        reject(new Error("Timed out waiting for websocket message"));
        return;
      }
      setTimeout(tick, 20);
    };
    tick();
  });
}
