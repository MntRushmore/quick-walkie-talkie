import { SignJWT, jwtVerify } from "jose";
import type { AppConfig } from "./config.js";
import { newId } from "./crypto.js";
import type { WalkieDb } from "./db.js";

// Sessions stay valid until the user signs out or deletes the account.
// New tokens carry no exp claim; older tokens (30-day exp) are still accepted below.
const LEGACY_EXPIRY_TOLERANCE_SEC = 60 * 60 * 24 * 365 * 100;
// Stored for bookkeeping only; sessions are no longer expired by time.
const SESSION_RECORD_TTL_SEC = 60 * 60 * 24 * 365 * 100;

export type SessionClaims = {
  userId: string;
  jti: string;
};

export async function issueSession(config: AppConfig, db: WalkieDb, userId: string): Promise<string> {
  const jti = newId();
  const now = Math.floor(Date.now() / 1000);
  const expiresAt = now + SESSION_RECORD_TTL_SEC;
  await db.insertSession(jti, userId, expiresAt * 1000);
  const secret = new TextEncoder().encode(config.jwtSecret);
  return new SignJWT({ sub: userId })
    .setProtectedHeader({ alg: "HS256" })
    .setJti(jti)
    .setIssuedAt(now)
    .setIssuer("quickwalkietalkie")
    .sign(secret);
}

export async function verifySession(config: AppConfig, db: WalkieDb, token: string): Promise<SessionClaims | null> {
  try {
    const secret = new TextEncoder().encode(config.jwtSecret);
    const { payload } = await jwtVerify(token, secret, {
      issuer: "quickwalkietalkie",
      algorithms: ["HS256"],
      // Accept tokens issued before sessions became non-expiring, even past their old 30-day exp.
      clockTolerance: LEGACY_EXPIRY_TOLERANCE_SEC,
    });
    if (!payload.sub || !payload.jti) return null;
    const session = await db.getSession(payload.jti);
    if (!session || session.user_id !== payload.sub) return null;
    if (!await db.getUser(payload.sub)) return null;
    return { userId: payload.sub, jti: payload.jti };
  } catch {
    return null;
  }
}
