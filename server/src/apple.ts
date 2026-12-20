import { createRemoteJWKSet, jwtVerify, type JWTPayload } from "jose";
import type { AppConfig } from "./config.js";

const appleJwks = createRemoteJWKSet(new URL("https://appleid.apple.com/auth/keys"));

export type AppleIdentity = {
  sub: string;
  email?: string;
};

export async function verifyAppleIdentityToken(
  config: AppConfig,
  identityToken: string,
): Promise<AppleIdentity> {
  if (config.appleAuthMode === "test") {
    const secret = new TextEncoder().encode(config.appleTestSecret);
    const { payload } = await jwtVerify(identityToken, secret, {
      algorithms: ["HS256"],
      audience: config.appleClientIds,
      issuer: "https://appleid.apple.com",
    });
    return identityFromPayload(payload);
  }

  const { payload } = await jwtVerify(identityToken, appleJwks, {
    algorithms: ["RS256"],
    audience: config.appleClientIds,
    issuer: "https://appleid.apple.com",
  });
  return identityFromPayload(payload);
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
