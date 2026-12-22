import { createHash } from "node:crypto";
import { createRemoteJWKSet, jwtVerify, type JWTPayload } from "jose";
import type { AppConfig } from "./config.js";

const googleJwks = createRemoteJWKSet(new URL("https://www.googleapis.com/oauth2/v3/certs"));

export type GoogleIdentity = {
  sub: string;
  email?: string;
  name?: string;
};

export async function verifyGoogleIdentityToken(
  config: AppConfig,
  identityToken: string,
  nonce?: string,
): Promise<GoogleIdentity> {
  if (config.googleClientIds.length === 0 && config.googleAuthMode !== "test") {
    throw new Error("Google sign-in is not configured");
  }

  const payload =
    config.googleAuthMode === "test"
      ? (
          await jwtVerify(identityToken, new TextEncoder().encode(config.googleTestSecret), {
            algorithms: ["HS256"],
            audience: config.googleClientIds.length ? config.googleClientIds : undefined,
            issuer: ["https://accounts.google.com", "accounts.google.com"],
          })
        ).payload
      : (
          await jwtVerify(identityToken, googleJwks, {
            algorithms: ["RS256"],
            audience: config.googleClientIds,
            issuer: ["https://accounts.google.com", "accounts.google.com"],
          })
        ).payload;

  if (nonce) {
    assertNonce(payload, nonce);
  }
  return identityFromPayload(payload);
}

function assertNonce(payload: JWTPayload, nonce: string): void {
  const claim = typeof payload.nonce === "string" ? payload.nonce : "";
  if (!claim) return;
  const hashed = createHash("sha256").update(nonce).digest("hex");
  if (claim !== nonce && claim !== hashed) {
    throw new Error("Google identity token nonce mismatch");
  }
}

function identityFromPayload(payload: JWTPayload): GoogleIdentity {
  if (!payload.sub) {
    throw new Error("Google identity token is missing sub");
  }
  return {
    sub: payload.sub,
    email: typeof payload.email === "string" ? payload.email : undefined,
    name: typeof payload.name === "string" ? payload.name : undefined,
  };
}
