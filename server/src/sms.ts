import type { AppConfig } from "./config.js";
import { smsEnabled } from "./config.js";

export async function sendSms(config: AppConfig, to: string, body: string): Promise<boolean> {
  if (!smsEnabled(config)) {
    console.log(`[quickwalkietalkie:sms:dev] to=${to} body=${body}`);
    return false;
  }

  const url = `https://api.twilio.com/2010-04-01/Accounts/${config.twilioAccountSid}/Messages.json`;
  const auth = Buffer.from(`${config.twilioAccountSid}:${config.twilioAuthToken}`).toString("base64");
  const params = new URLSearchParams({
    To: to,
    From: config.twilioFromNumber,
    Body: body,
  });

  const response = await fetch(url, {
    method: "POST",
    headers: {
      Authorization: `Basic ${auth}`,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: params,
  });

  if (!response.ok) {
    const text = await response.text();
    console.error(`[quickwalkietalkie:sms] Twilio error ${response.status}: ${text}`);
    return false;
  }
  return true;
}
