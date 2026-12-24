import { createRemoteJWKSet, jwtVerify } from "jose";
import type { AppConfig } from "./config.js";

// Firebase Auth ID tokens are signed by Google with RS256; the public keys are published as a JWK set.
const firebaseJwks = createRemoteJWKSet(
  new URL("https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com"),
);

export type FirebasePhoneIdentity = {
  uid: string;
  phone: string;
};

export async function verifyFirebasePhoneToken(config: AppConfig, idToken: string): Promise<FirebasePhoneIdentity> {
  const projectId = config.firebaseProjectId;
  if (!projectId && config.firebaseAuthMode !== "test") {
    throw new Error("Firebase phone sign-in is not configured");
  }

  const payload =
    config.firebaseAuthMode === "test"
      ? (
          await jwtVerify(idToken, new TextEncoder().encode(config.firebaseTestSecret), {
            algorithms: ["HS256"],
            audience: projectId || undefined,
            issuer: projectId ? `https://securetoken.google.com/${projectId}` : undefined,
          })
        ).payload
      : (
          await jwtVerify(idToken, firebaseJwks, {
            algorithms: ["RS256"],
            audience: projectId,
            issuer: `https://securetoken.google.com/${projectId}`,
          })
        ).payload;

  if (!payload.sub) throw new Error("Firebase ID token is missing sub");
  const firebase = payload.firebase as { sign_in_provider?: string } | undefined;
  if (firebase?.sign_in_provider && firebase.sign_in_provider !== "phone") {
    throw new Error("Firebase ID token is not from phone sign-in");
  }
  const phone = typeof payload.phone_number === "string" ? payload.phone_number : "";
  if (!/^\+[1-9]\d{5,14}$/.test(phone)) {
    throw new Error("Firebase ID token has no verified phone number");
  }
  return { uid: payload.sub, phone };
}
