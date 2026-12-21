import { importPKCS8, SignJWT } from "jose";
import type { AppConfig } from "./config.js";
import type { PushPayload } from "./push-types.js";

type ServiceAccount = {
  project_id?: string;
  client_email?: string;
  private_key?: string;
  token_uri?: string;
};

let cachedAccess: { token: string; expiresAt: number } | null = null;

export async function sendFcm(config: AppConfig, deviceToken: string, payload: PushPayload): Promise<void> {
  const account = parseServiceAccount(config.fcmServiceAccountJson);
  if (!account?.project_id || !account.client_email || !account.private_key) {
    console.log("[quickwalkietalkie:fcm] skip android push: FCM_SERVICE_ACCOUNT_JSON is missing project credentials");
    return;
  }

  try {
    const accessToken = await fcmAccessToken(account);
    const response = await fetch(`https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`, {
      method: "POST",
      headers: {
        authorization: `Bearer ${accessToken}`,
        "content-type": "application/json",
      },
      body: JSON.stringify({
        message: {
          token: deviceToken,
          notification: { title: payload.title, body: payload.body },
          data: payload.data,
          android: { priority: "HIGH" },
        },
      }),
    });
    if (!response.ok) {
      const text = await response.text();
      console.error("[quickwalkietalkie:fcm] send failed", response.status, text);
    }
  } catch (error) {
    console.error("[quickwalkietalkie:fcm] failed to send push", error);
  }
}

function parseServiceAccount(raw: string): ServiceAccount | null {
  try {
    return JSON.parse(raw) as ServiceAccount;
  } catch {
    console.error("[quickwalkietalkie:fcm] FCM_SERVICE_ACCOUNT_JSON is not valid JSON");
    return null;
  }
}

async function fcmAccessToken(account: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedAccess && cachedAccess.expiresAt - 60 > now) {
    return cachedAccess.token;
  }

  const tokenUri = account.token_uri || "https://oauth2.googleapis.com/token";
  const key = await importPKCS8(account.private_key!.replace(/\\n/g, "\n"), "RS256");
  const assertion = await new SignJWT({ scope: "https://www.googleapis.com/auth/firebase.messaging" })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" })
    .setIssuer(account.client_email!)
    .setSubject(account.client_email!)
    .setAudience(tokenUri)
    .setIssuedAt(now)
    .setExpirationTime(now + 3600)
    .sign(key);

  const response = await fetch(tokenUri, {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  const body = (await response.json()) as { access_token?: string; expires_in?: number; error?: string };
  if (!response.ok || !body.access_token) {
    throw new Error(body.error ?? `FCM token exchange failed (${response.status})`);
  }
  cachedAccess = { token: body.access_token, expiresAt: now + (body.expires_in ?? 3600) };
  return body.access_token;
}
