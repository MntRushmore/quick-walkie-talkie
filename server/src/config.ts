export const DEFAULT_APPLE_CLIENT_IDS = [
  "com.rushilchopra.quickwalkietalkie",
  "com.rushilchopra.quickwalkietalkie.watchkitapp",
] as const;

export const DEFAULT_GOOGLE_IOS_CLIENT_ID =
  "351541500675-grqj6mpg2r25f3f4a0st7pmfe4rbm96o.apps.googleusercontent.com";

export const DEFAULT_APNS_TOPIC = "com.rushilchopra.quickwalkietalkie.watchkitapp";
export const IOS_APNS_TOPIC = "com.rushilchopra.quickwalkietalkie";
export const WATCHOS_APNS_TOPIC = "com.rushilchopra.quickwalkietalkie.watchkitapp";

export type AppConfig = {
  port: number;
  host: string;
  dbPath: string;
  clipsDir: string;
  jwtSecret: string;
  otpPepper: string;
  appleClientId: string;
  appleClientIds: string[];
  appleAuthMode: "apple" | "test";
  appleTestSecret: string;
  googleClientIds: string[];
  googleAuthMode: "google" | "test";
  googleTestSecret: string;
  devOtp: boolean;
  clipTtlMs: number;
  conversationAudioCap: number;
  databaseUrl: string;
  databaseAuthToken: string;
  firebaseProjectId: string;
  firebaseAuthMode: "firebase" | "test";
  firebaseTestSecret: string;
  twilioAccountSid: string;
  twilioAuthToken: string;
  twilioFromNumber: string;
  apnsKeyId: string;
  apnsTeamId: string;
  apnsBundleId: string;
  apnsTopic: string;
  apnsKeyP8: string;
  apnsProduction: boolean;
  fcmServiceAccountJson: string;
  reviewPhone: string;
  reviewOtp: string;
};

function splitIds(value: string): string[] {
  return value
    .split(",")
    .map((item) => item.trim())
    .filter(Boolean);
}

function uniqueIds(values: string[]): string[] {
  return [...new Set(values)];
}

function env(name: string, fallback = ""): string {
  return process.env[name]?.trim() || fallback;
}

export function loadConfig(overrides: Partial<AppConfig> = {}): AppConfig {
  const twilioAccountSid = overrides.twilioAccountSid ?? env("TWILIO_ACCOUNT_SID");
  const twilioAuthToken = overrides.twilioAuthToken ?? env("TWILIO_AUTH_TOKEN");
  const twilioFromNumber = overrides.twilioFromNumber ?? env("TWILIO_FROM_NUMBER");
  const smsConfigured = Boolean(twilioAccountSid && twilioAuthToken && twilioFromNumber);
  const nodeEnv = env("NODE_ENV", "development");

  const config: AppConfig = {
    port: overrides.port ?? Number(env("PORT", "8787")),
    host: overrides.host ?? env("HOST", "0.0.0.0"),
    dbPath: overrides.dbPath ?? env("WALKIE_DB_PATH", "data/quickwalkietalkie.sqlite"),
    clipsDir: overrides.clipsDir ?? env("WALKIE_CLIPS_DIR", "data/clips"),
    jwtSecret: overrides.jwtSecret ?? env("JWT_SECRET", "quickwalkietalkie-dev-jwt-secret-change-me"),
    otpPepper: overrides.otpPepper ?? env("OTP_PEPPER", "quickwalkietalkie-dev-otp-pepper"),
    appleClientId: overrides.appleClientId ?? env("APPLE_CLIENT_ID", DEFAULT_APPLE_CLIENT_IDS[0]),
    appleClientIds: [],
    appleAuthMode: overrides.appleAuthMode ?? (env("APPLE_AUTH_MODE", "apple") === "test" ? "test" : "apple"),
    appleTestSecret: overrides.appleTestSecret ?? env("APPLE_TEST_SECRET", "quickwalkietalkie-apple-test-secret"),
    googleClientIds: uniqueIds([
      ...(overrides.googleClientIds ?? []),
      ...splitIds(env("GOOGLE_CLIENT_IDS")),
      ...splitIds(env("GOOGLE_IOS_CLIENT_ID")),
      ...splitIds(env("GOOGLE_ANDROID_CLIENT_ID")),
      ...splitIds(env("GOOGLE_WEB_CLIENT_ID")),
      DEFAULT_GOOGLE_IOS_CLIENT_ID,
    ]),
    googleAuthMode: overrides.googleAuthMode ?? (env("GOOGLE_AUTH_MODE", "google") === "test" ? "test" : "google"),
    googleTestSecret: overrides.googleTestSecret ?? env("GOOGLE_TEST_SECRET", "quickwalkietalkie-google-test-secret"),
    devOtp: overrides.devOtp ?? (env("DEV_OTP") === "1" || (!smsConfigured && nodeEnv !== "production")),
    clipTtlMs: overrides.clipTtlMs ?? Number(env("CLIP_TTL_MS", String(30 * 24 * 60 * 60 * 1000))),
    conversationAudioCap: overrides.conversationAudioCap ?? Number(env("CONVERSATION_AUDIO_CAP", "500")),
    databaseUrl: overrides.databaseUrl ?? (env("TURSO_DATABASE_URL") || env("LIBSQL_URL") || (env("DATABASE_URL").startsWith("libsql://") || env("DATABASE_URL").startsWith("https://") ? env("DATABASE_URL") : "")),
    databaseAuthToken: overrides.databaseAuthToken ?? (env("TURSO_AUTH_TOKEN") || env("LIBSQL_AUTH_TOKEN")),
    twilioAccountSid,
    twilioAuthToken,
    twilioFromNumber,
    apnsKeyId: overrides.apnsKeyId ?? env("APNS_KEY_ID"),
    apnsTeamId: overrides.apnsTeamId ?? env("APNS_TEAM_ID", "SG4YJW2K5Z"),
    apnsBundleId: overrides.apnsBundleId ?? env("APNS_BUNDLE_ID", DEFAULT_APNS_TOPIC),
    apnsTopic: overrides.apnsTopic ?? (env("APNS_TOPIC") || DEFAULT_APNS_TOPIC),
    apnsKeyP8: overrides.apnsKeyP8 ?? env("APNS_KEY_P8"),
    apnsProduction: overrides.apnsProduction ?? env("APNS_PRODUCTION") === "1",
    fcmServiceAccountJson: overrides.fcmServiceAccountJson ?? env("FCM_SERVICE_ACCOUNT_JSON"),
    firebaseProjectId: overrides.firebaseProjectId ?? env("FIREBASE_PROJECT_ID"),
    firebaseAuthMode: overrides.firebaseAuthMode ?? (env("FIREBASE_AUTH_MODE", "firebase") === "test" ? "test" : "firebase"),
    firebaseTestSecret: overrides.firebaseTestSecret ?? env("FIREBASE_TEST_SECRET", "quickwalkietalkie-firebase-test-secret"),
    reviewPhone: overrides.reviewPhone ?? env("REVIEW_PHONE"),
    reviewOtp: overrides.reviewOtp ?? env("REVIEW_OTP"),
  };

  config.appleClientIds = uniqueIds([
    ...(overrides.appleClientIds ?? []),
    ...splitIds(env("APPLE_CLIENT_IDS")),
    ...splitIds(overrides.appleClientId ?? ""),
    ...splitIds(env("APPLE_CLIENT_ID")),
    ...DEFAULT_APPLE_CLIENT_IDS,
  ]);
  if (!config.appleClientIds.includes(config.appleClientId)) {
    config.appleClientIds.unshift(config.appleClientId);
  }

  return config;
}

export function smsEnabled(config: AppConfig): boolean {
  return Boolean(config.twilioAccountSid && config.twilioAuthToken && config.twilioFromNumber);
}

export function apnsEnabled(config: AppConfig): boolean {
  return Boolean(config.apnsKeyId && config.apnsTeamId && config.apnsKeyP8);
}

export function fcmEnabled(config: AppConfig): boolean {
  return Boolean(config.fcmServiceAccountJson);
}

export function googleAuthEnabled(config: AppConfig): boolean {
  return config.googleAuthMode === "test" || config.googleClientIds.length > 0;
}
