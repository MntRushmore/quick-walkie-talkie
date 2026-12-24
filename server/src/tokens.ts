import { SignJWT, jwtVerify } from "jose";
import type { AppConfig } from "./config.js";
import { newId } from "./crypto.js";
import type { WalkieDb } from "./db.js";

const SESSION_TTL_SEC = 60 * 60 * 24 * 30;

export type SessionClaims = {
  userId: string;
  jti: string;
};

export async function issueSession(config: AppConfig, db: WalkieDb, userId: string): Promise<string> {
  const jti = newId();
  const now = Math.floor(Date.now() / 1000);
  const expiresAt = now + SESSION_TTL_SEC;
  await db.insertSession(jti, userId, expiresAt * 1000);
  const secret = new TextEncoder().encode(config.jwtSecret);
  return new SignJWT({ sub: userId })
    .setProtectedHeader({ alg: "HS256" })
    .setJti(jti)
    .setIssuedAt(now)
    .setExpirationTime(expiresAt)
    .setIssuer("quickwalkietalkie")
    .sign(secret);
}

export async function verifySession(config: AppConfig, db: WalkieDb, token: string): Promise<SessionClaims | null> {
  try {
    const secret = new TextEncoder().encode(config.jwtSecret);
    const { payload } = await jwtVerify(token, secret, { issuer: "quickwalkietalkie", algorithms: ["HS256"] });
    if (!payload.sub || !payload.jti) return null;
    const session = await db.getSession(payload.jti);
    if (!session || session.user_id !== payload.sub) return null;
    if (session.expires_at <= Date.now()) {
      await db.deleteSession(payload.jti);
      return null;
    }
    if (!await db.getUser(payload.sub)) return null;
    return { userId: payload.sub, jti: payload.jti };
  } catch {
    return null;
  }
}
