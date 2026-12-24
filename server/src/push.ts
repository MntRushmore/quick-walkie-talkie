import type { AppConfig } from "./config.js";
import { apnsEnabled, fcmEnabled, IOS_APNS_TOPIC, WATCHOS_APNS_TOPIC } from "./config.js";
import type { DevicePlatform, DeviceRow, WalkieDb } from "./db.js";
import { sendApns } from "./apns.js";
import { sendFcm } from "./fcm.js";
import type { PushPayload } from "./push-types.js";

export type { PushPayload };

const PLATFORMS = new Set<DevicePlatform>(["ios", "ipados", "watchos", "android"]);

export function normalizePlatform(value: unknown, fallback: DevicePlatform = "watchos"): DevicePlatform | null {
  if (value == null || value === "") return fallback;
  const platform = String(value).trim().toLowerCase();
  if (platform === "iphone" || platform === "ipad") return platform === "ipad" ? "ipados" : "ios";
  if (PLATFORMS.has(platform as DevicePlatform)) return platform as DevicePlatform;
  return null;
}

export function apnsTopicForPlatform(platform: DevicePlatform, config?: Pick<AppConfig, "apnsTopic">): string {
  if (platform === "watchos") return WATCHOS_APNS_TOPIC;
  if (platform === "ios" || platform === "ipados") return IOS_APNS_TOPIC;
  return config?.apnsTopic || WATCHOS_APNS_TOPIC;
}

export function isApplePlatform(platform: DevicePlatform): boolean {
  return platform === "ios" || platform === "ipados" || platform === "watchos";
}

export function isValidPushToken(token: string, platform: DevicePlatform): boolean {
  if (platform === "android") {
    return /^[A-Za-z0-9_:\-]{20,4096}$/.test(token);
  }
  return /^[0-9a-fA-F]{32,200}$/.test(token);
}

export function storedPushToken(token: string, platform: DevicePlatform): string {
  return platform === "android" ? token : token.toLowerCase();
}

export async function sendPushToUser(
  config: AppConfig,
  db: WalkieDb,
  userId: string,
  payload: PushPayload,
): Promise<void> {
  const devices = await db.listDevices(userId);
  if (devices.length === 0) return;

  await Promise.all(devices.map((device) => sendPushToDevice(config, device, payload)));
}

async function sendPushToDevice(config: AppConfig, device: DeviceRow, payload: PushPayload): Promise<void> {
  if (device.platform === "android") {
    if (!fcmEnabled(config)) {
      console.log(`[quickwalkietalkie:fcm] skip android push to ${device.user_id}: FCM_SERVICE_ACCOUNT_JSON is not configured`);
      return;
    }
    await sendFcm(config, device.apns_token, payload);
    return;
  }

  if (!apnsEnabled(config)) {
    console.log(`[quickwalkietalkie:apns:dev] skip ${device.platform} push to ${device.user_id}: ${payload.body}`);
    return;
  }

  const topic = apnsTopicForPlatform(device.platform, config);
  await sendApns(config, device.apns_token, topic, payload);
}
