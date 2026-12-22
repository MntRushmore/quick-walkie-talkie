import { createHash } from "node:crypto";
import { createRemoteJWKSet, decodeJwt, jwtVerify, type JWTPayload } from "jose";
import type { AppConfig } from "./config.js";

const appleJwks = createRemoteJWKSet(new URL("https://appleid.apple.com/auth/keys"));

export type AppleIdentity = {
  sub: string;
  email?: string;
};

export async function verifyAppleIdentityToken(
  config: AppConfig,
  identityToken: string,
  nonce?: string,
): Promise<AppleIdentity> {
  const audiences = appleAudiences(config, identityToken);
  if (config.appleAuthMode === "test") {
    const secret = new TextEncoder().encode(config.appleTestSecret);
    const { payload } = await jwtVerify(identityToken, secret, {
      algorithms: ["HS256"],
      audience: audiences,
      issuer: "https://appleid.apple.com",
    });
    if (nonce) assertNonce(payload, nonce);
    return identityFromPayload(payload);
  }

  const { payload } = await jwtVerify(identityToken, appleJwks, {
    algorithms: ["RS256"],
    audience: audiences,
    issuer: "https://appleid.apple.com",
  });
  if (nonce) assertNonce(payload, nonce);
  return identityFromPayload(payload);
}

function appleAudiences(config: AppConfig, identityToken: string): string[] {
  const allowed = new Set(config.appleClientIds);
  try {
    const aud = decodeJwt(identityToken).aud;
    const tokenAud = Array.isArray(aud) ? aud : aud ? [aud] : [];
    for (const value of tokenAud) {
      if (typeof value === "string" && allowed.has(value)) {
        return [...allowed];
      }
    }
  } catch {
    // Fall through to the configured audience list; jwtVerify will reject bad tokens.
  }
  return [...allowed];
}

function assertNonce(payload: JWTPayload, nonce: string): void {
  const claim = typeof payload.nonce === "string" ? payload.nonce : "";
  if (!claim) return;
  const hashed = createHash("sha256").update(nonce).digest("hex");
  if (claim !== nonce && claim !== hashed) {
    throw new Error("Apple identity token nonce mismatch");
  }
}

function identityFromPayload(payload: JWTPayload): AppleIdentity {
  if (!payload.sub) {
    throw new Error("Apple identity token is missing sub");
  }
  return {
    sub: payload.sub,
    email: typeof payload.email === "string" ? payload.email : undefined,
  };
}
