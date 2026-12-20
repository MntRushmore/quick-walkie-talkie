export type AppConfig = {
  port: number;
  host: string;
  dbPath: string;
  clipsDir: string;
  jwtSecret: string;
  otpPepper: string;
  appleClientId: string;
  appleAuthMode: "apple" | "test";
  appleTestSecret: string;
  devOtp: boolean;
  clipTtlMs: number;
  twilioAccountSid: string;
  twilioAuthToken: string;
  twilioFromNumber: string;
  apnsKeyId: string;
  apnsTeamId: string;
  apnsBundleId: string;
  apnsKeyP8: string;
  apnsProduction: boolean;
  reviewPhone: string;
  reviewOtp: string;
};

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
    appleClientId: overrides.appleClientId ?? env("APPLE_CLIENT_ID", "com.rushilchopra.quickwalkietalkie"),
    appleAuthMode: overrides.appleAuthMode ?? (env("APPLE_AUTH_MODE", "apple") === "test" ? "test" : "apple"),
    appleTestSecret: overrides.appleTestSecret ?? env("APPLE_TEST_SECRET", "quickwalkietalkie-apple-test-secret"),
    devOtp: overrides.devOtp ?? (env("DEV_OTP") === "1" || (!smsConfigured && nodeEnv !== "production")),
    clipTtlMs: overrides.clipTtlMs ?? Number(env("CLIP_TTL_MS", String(24 * 60 * 60 * 1000))),
    twilioAccountSid,
    twilioAuthToken,
    twilioFromNumber,
    apnsKeyId: overrides.apnsKeyId ?? env("APNS_KEY_ID"),
    apnsTeamId: overrides.apnsTeamId ?? env("APNS_TEAM_ID", "SG4YJW2K5Z"),
    apnsBundleId: overrides.apnsBundleId ?? env("APNS_BUNDLE_ID", "com.rushilchopra.quickwalkietalkie"),
    apnsKeyP8: overrides.apnsKeyP8 ?? env("APNS_KEY_P8"),
    apnsProduction: overrides.apnsProduction ?? env("APNS_PRODUCTION") === "1",
    reviewPhone: overrides.reviewPhone ?? env("REVIEW_PHONE"),
    reviewOtp: overrides.reviewOtp ?? env("REVIEW_OTP"),
  };

  return config;
}

export function smsEnabled(config: AppConfig): boolean {
  return Boolean(config.twilioAccountSid && config.twilioAuthToken && config.twilioFromNumber);
}

export function apnsEnabled(config: AppConfig): boolean {
  return Boolean(config.apnsKeyId && config.apnsTeamId && config.apnsBundleId && config.apnsKeyP8);
}
