import { connect } from "node:http2";
import { importPKCS8, SignJWT } from "jose";
import type { AppConfig } from "./config.js";
import { apnsEnabled } from "./config.js";
import type { WalkieDb } from "./db.js";

type PushPayload = {
  title: string;
  body: string;
  data: Record<string, string>;
};

let cachedToken: { jwt: string; createdAt: number } | null = null;

export async function sendPushToUser(
  config: AppConfig,
  db: WalkieDb,
  userId: string,
  payload: PushPayload,
): Promise<void> {
  if (!apnsEnabled(config)) {
    console.log(`[quickwalkietalkie:apns:dev] skip push to ${userId}: ${payload.body}`);
    return;
  }

  const tokens = db.listDeviceTokens(userId);
  if (tokens.length === 0) return;

  try {
    const jwt = await apnsJwt(config);
    await Promise.all(tokens.map((token) => sendOne(config, jwt, token, payload)));
  } catch (error) {
    console.error("[quickwalkietalkie:apns] failed to send push", error);
  }
}

async function apnsJwt(config: AppConfig): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && now - cachedToken.createdAt < 50 * 60) {
    return cachedToken.jwt;
  }
  const key = await importPKCS8(config.apnsKeyP8.replace(/\\n/g, "\n"), "ES256");
  const jwt = await new SignJWT({})
    .setProtectedHeader({ alg: "ES256", kid: config.apnsKeyId })
    .setIssuer(config.apnsTeamId)
    .setIssuedAt(now)
    .sign(key);
  cachedToken = { jwt, createdAt: now };
  return jwt;
}

function sendOne(config: AppConfig, jwt: string, deviceToken: string, payload: PushPayload): Promise<void> {
  const host = config.apnsProduction ? "https://api.push.apple.com" : "https://api.sandbox.push.apple.com";
  const body = JSON.stringify({
    aps: {
      alert: { title: payload.title, body: payload.body },
      sound: "default",
      "mutable-content": 1,
    },
    ...payload.data,
  });

  return new Promise((resolve) => {
    const client = connect(host);
    client.on("error", (error) => {
      console.error("[quickwalkietalkie:apns] connection error", error);
      resolve();
    });

    const req = client.request({
      ":method": "POST",
      ":path": `/3/device/${deviceToken}`,
      authorization: `bearer ${jwt}`,
      "apns-topic": config.apnsBundleId,
      "apns-push-type": "alert",
      "apns-priority": "10",
      "content-type": "application/json",
    });

    req.setEncoding("utf8");
    let response = "";
    req.on("data", (chunk) => {
      response += chunk;
    });
    req.on("end", () => {
      if (response) console.error("[quickwalkietalkie:apns] response", response);
      client.close();
      resolve();
    });
    req.on("error", (error) => {
      console.error("[quickwalkietalkie:apns] request error", error);
      client.close();
      resolve();
    });
    req.end(body);
  });
}
