import { mkdirSync, readFileSync, unlinkSync, writeFileSync } from "node:fs";
import { createServer, type Server } from "node:http";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import cors from "cors";
import express, { type NextFunction, type Request, type Response } from "express";
import { isSupportedClipMime, normalizeClipMime, playbackContentType } from "./clips.js";
import { isValidPushToken, normalizePlatform, sendPushToUser, storedPushToken } from "./push.js";
import { verifyAppleIdentityToken } from "./apple.js";
import { verifyGoogleIdentityToken } from "./google.js";
import { apnsEnabled, fcmEnabled, googleAuthEnabled, loadConfig, type AppConfig } from "./config.js";
import { hashSecret, newId, newOtpCode, safeEqualHex } from "./crypto.js";
import { WalkieDb, type InviteRow, type UserRow } from "./db.js";
import { toE164 } from "./phone.js";
import { attachRealtime, type RelayHub } from "./realtime.js";
import { sendSms } from "./sms.js";
import { issueSession, verifySession } from "./tokens.js";

const OTP_TTL_MS = 10 * 60 * 1000;
const OTP_WINDOW_MS = 15 * 60 * 1000;
const OTP_MAX_REQUESTS = 5;
const OTP_MAX_ATTEMPTS = 5;
const MAX_CLIP_BYTES = 1_500_000;

type AuthedRequest = Request & { user: UserRow; jti: string };

export type WalkieServer = {
  app: express.Express;
  server: Server;
  db: WalkieDb;
  config: AppConfig;
  hub: RelayHub;
  listen: (port?: number, host?: string) => Promise<number>;
  close: () => Promise<void>;
};

export function createWalkieServer(overrides: Partial<AppConfig> = {}): WalkieServer {
  const config = loadConfig(overrides);
  mkdirSync(config.clipsDir, { recursive: true });
  const db = new WalkieDb(config.dbPath);
  const app = express();
  const publicDir = fileURLToPath(new URL("../public", import.meta.url));

  app.disable("x-powered-by");
  app.use(cors());
  app.use(express.json({ limit: "2mb" }));
  app.use(express.static(publicDir, { index: false, extensions: ["html"] }));

  app.get("/health", (_req, res) => {
    res.json({
      ok: true,
      name: "Quick Walkie Talkie",
      appleSignIn: true,
      googleSignIn: googleAuthEnabled(config),
      apns: apnsEnabled(config),
      fcm: fcmEnabled(config),
    });
  });

  app.get("/", (_req, res) => {
    res.type("html").send(readFileSync(join(publicDir, "index.html"), "utf8"));
  });
  app.get("/privacy", (_req, res) => {
    res.type("html").send(readFileSync(join(publicDir, "privacy.html"), "utf8"));
  });
  app.get("/support", (_req, res) => {
    res.type("html").send(readFileSync(join(publicDir, "support.html"), "utf8"));
  });

  app.post("/auth/otp/request", async (req, res) => {
    const phone = toE164(String(req.body?.phone ?? ""));
    if (!phone) return badRequest(res, "Enter a valid phone number.");
    await issueOtp(phone, res);
  });

  app.post("/auth/otp/verify", async (req, res) => {
    const phone = toE164(String(req.body?.phone ?? ""));
    const code = String(req.body?.code ?? "").trim();
    if (!phone || !/^\d{6}$/.test(code)) return badRequest(res, "Enter the 6-digit code.");
    if (!consumeOtp(phone, code)) return unauthorized(res, "That code is invalid or expired.");

    let user = db.getUserByPhone(phone);
    if (!user) {
      user = {
        id: newId(),
        apple_sub: null,
        google_sub: null,
        phone_e164: phone,
        display_name: defaultName(phone),
        created_at: Date.now(),
      };
      db.insertUser(user);
    }
    db.attachInvitesToUser(user.id, phone);
    const token = await issueSession(config, db, user.id);
    res.json({ token, user: publicUser(user) });
  });

  app.post("/auth/apple", async (req, res) => {
    const identityToken = String(req.body?.identityToken ?? "");
    const fullName = typeof req.body?.fullName === "string" ? req.body.fullName.trim() : "";
    const nonce = typeof req.body?.nonce === "string" ? req.body.nonce.trim() : "";
    if (!identityToken) return badRequest(res, "Missing Apple identity token.");
    try {
      const identity = await verifyAppleIdentityToken(config, identityToken, nonce || undefined);
      let user = db.getUserByAppleSub(identity.sub);
      if (!user) {
        user = {
          id: newId(),
          apple_sub: identity.sub,
          google_sub: null,
          phone_e164: null,
          display_name: fullName || "Quick Walkie Talkie User",
          created_at: Date.now(),
        };
        db.insertUser(user);
      } else if (fullName && user.display_name === "Quick Walkie Talkie User") {
        db.updateUser(user.id, { display_name: fullName });
        user = db.getUser(user.id)!;
      }
      const token = await issueSession(config, db, user.id);
      res.json({ token, user: publicUser(user) });
    } catch (error) {
      console.error("[quickwalkietalkie:apple] identity token rejected", error instanceof Error ? error.message : error);
      unauthorized(res, "Apple sign-in could not be verified.");
    }
  });

  app.post("/auth/google", async (req, res) => {
    const identityToken = String(req.body?.identityToken ?? req.body?.idToken ?? "");
    const fullName = typeof req.body?.fullName === "string" ? req.body.fullName.trim() : "";
    const nonce = typeof req.body?.nonce === "string" ? req.body.nonce.trim() : "";
    if (!googleAuthEnabled(config)) {
      return res.status(503).json({ error: "Google sign-in is not configured on the server." });
    }
    if (!identityToken) return badRequest(res, "Missing Google identity token.");
    try {
      const identity = await verifyGoogleIdentityToken(config, identityToken, nonce || undefined);
      let user = db.getUserByGoogleSub(identity.sub);
      if (!user) {
        user = {
          id: newId(),
          apple_sub: null,
          google_sub: identity.sub,
          phone_e164: null,
          display_name: fullName || identity.name || "Quick Walkie Talkie User",
          created_at: Date.now(),
        };
        db.insertUser(user);
      } else if ((fullName || identity.name) && user.display_name === "Quick Walkie Talkie User") {
        db.updateUser(user.id, { display_name: fullName || identity.name || user.display_name });
        user = db.getUser(user.id)!;
      }
      const token = await issueSession(config, db, user.id);
      res.json({ token, user: publicUser(user) });
    } catch (error) {
      console.error("[quickwalkietalkie:google] identity token rejected", error instanceof Error ? error.message : error);
      unauthorized(res, "Google sign-in could not be verified.");
    }
  });

  app.get("/me", requireAuth, (req, res) => {
    res.json({ user: publicUser((req as AuthedRequest).user) });
  });

  app.patch("/me", requireAuth, (req, res) => {
    const user = (req as AuthedRequest).user;
    const displayName = typeof req.body?.displayName === "string" ? req.body.displayName.trim() : "";
    if (!displayName || displayName.length > 40) return badRequest(res, "Display name must be 1–40 characters.");
    db.updateUser(user.id, { display_name: displayName });
    res.json({ user: publicUser(db.getUser(user.id)!) });
  });

  app.post("/auth/logout", requireAuth, (req, res) => {
    db.deleteSession((req as AuthedRequest).jti);
    res.json({ ok: true });
  });

  app.delete("/me", requireAuth, (req, res) => {
    const user = (req as AuthedRequest).user;
    for (const clip of db.listClipsForUser(user.id)) {
      safeUnlink(clip.path);
    }
    db.deleteUser(user.id);
    res.json({ ok: true });
  });

  app.post("/auth/link-phone/request", requireAuth, async (req, res) => {
    const phone = toE164(String(req.body?.phone ?? ""));
    if (!phone) return badRequest(res, "Enter a valid phone number.");
    const existing = db.getUserByPhone(phone);
    const user = (req as AuthedRequest).user;
    if (existing && existing.id !== user.id) {
      return conflict(res, "That phone number is already linked to another Quick Walkie Talkie account.");
    }
    await issueOtp(phone, res);
  });

  app.post("/auth/link-phone/verify", requireAuth, async (req, res) => {
    const user = (req as AuthedRequest).user;
    const phone = toE164(String(req.body?.phone ?? ""));
    const code = String(req.body?.code ?? "").trim();
    if (!phone || !/^\d{6}$/.test(code)) return badRequest(res, "Enter the 6-digit code.");
    if (!consumeOtp(phone, code)) return unauthorized(res, "That code is invalid or expired.");
    const existing = db.getUserByPhone(phone);
    if (existing && existing.id !== user.id) {
      return conflict(res, "That phone number is already linked to another Quick Walkie Talkie account.");
    }
    db.updateUser(user.id, { phone_e164: phone });
    db.attachInvitesToUser(user.id, phone);
    res.json({ user: publicUser(db.getUser(user.id)!) });
  });

  const registerDevice = (req: Request, res: Response) => {
    const token = String(req.body?.token ?? "").trim();
    const platform = normalizePlatform(req.body?.platform, "watchos");
    if (!platform) return badRequest(res, "Invalid device platform.");
    if (!isValidPushToken(token, platform)) return badRequest(res, "Invalid push token.");
    db.upsertDevice((req as AuthedRequest).user.id, storedPushToken(token, platform), Date.now(), platform);
    res.json({ ok: true, platform });
  };

  app.post("/devices/apns", requireAuth, registerDevice);
  app.post("/devices/push", requireAuth, registerDevice);

  app.post("/contacts/lookup", requireAuth, (req, res) => {
    const phone = toE164(String(req.body?.phone ?? ""));
    if (!phone) return badRequest(res, "Enter a valid phone number.");
    const found = db.getUserByPhone(phone);
    res.json({
      phone,
      registered: Boolean(found),
      displayName: found?.display_name ?? null,
    });
  });

  app.post("/invites", requireAuth, async (req, res) => {
    const user = (req as AuthedRequest).user;
    const phone = toE164(String(req.body?.phone ?? ""));
    if (!phone) return badRequest(res, "Enter a valid phone number.");
    if (user.phone_e164 && user.phone_e164 === phone) return badRequest(res, "You cannot invite your own number.");

    const recipient = db.getUserByPhone(phone) ?? null;
    if (recipient && recipient.id === user.id) return badRequest(res, "You cannot invite yourself.");
    if (db.isBlocked(user.id, recipient?.id ?? null, phone) || (recipient && db.isBlocked(recipient.id, user.id, user.phone_e164))) {
      return forbidden(res, "This person is blocked.");
    }
    if (recipient && db.areFriends(user.id, recipient.id)) {
      return conflict(res, "You are already connected.");
    }

    const existing = db.pendingInviteBetween(user.id, phone);
    if (existing) {
      return res.json({ invite: publicInvite(existing) });
    }

    const invite: InviteRow = {
      id: newId(),
      from_user_id: user.id,
      to_user_id: recipient?.id ?? null,
      to_phone_e164: phone,
      status: "pending",
      created_at: Date.now(),
    };
    db.insertInvite(invite);

    if (recipient) {
      hub.send(recipient.id, { type: "invite", invite: publicInvite(invite, user) });
      await sendPushToUser(config, db, recipient.id, {
        title: "Quick Walkie Talkie",
        body: `${user.display_name} wants to walkie-talkie`,
        data: { type: "invite", inviteId: invite.id },
      });
    } else {
      await sendSms(
        config,
        phone,
        `${user.display_name} invited you to Quick Walkie Talkie. Open the app on iPhone, iPad, Apple Watch, or Android and sign in with this phone number to Accept or Decline.`,
      );
    }

    res.status(201).json({ invite: publicInvite(invite) });
  });

  app.get("/invites", requireAuth, (req, res) => {
    const user = (req as AuthedRequest).user;
    const incoming = db.listIncomingInvites(user.id, user.phone_e164).map((invite) => publicInvite(invite));
    const outgoing = db.listOutgoingInvites(user.id).map((invite) => publicInvite(invite));
    res.json({ incoming, outgoing });
  });

  app.post("/invites/:id/accept", requireAuth, (req, res) => {
    const user = (req as AuthedRequest).user;
    const invite = db.getInvite(req.params.id);
    if (!invite || invite.status !== "pending") return notFound(res, "Invite not found.");
    if (!isInviteRecipient(invite, user)) return forbidden(res, "This invite is not for you.");
    const sender = db.getUser(invite.from_user_id);
    if (!sender) return notFound(res, "Invite not found.");
    if (db.eitherBlocked(user, sender)) return forbidden(res, "This person is blocked.");

    db.setInviteStatus(invite.id, "accepted", user.id);
    db.addFriendship(user.id, sender.id, Date.now());
    hub.send(sender.id, { type: "invite_accepted", userId: user.id, displayName: user.display_name });
    hub.send(user.id, { type: "invite_accepted", userId: sender.id, displayName: sender.display_name });
    res.json({ ok: true, contact: publicContact(sender, hub.isOnline(sender.id)) });
  });

  app.post("/invites/:id/decline", requireAuth, (req, res) => {
    const user = (req as AuthedRequest).user;
    const invite = db.getInvite(req.params.id);
    if (!invite || invite.status !== "pending") return notFound(res, "Invite not found.");
    if (!isInviteRecipient(invite, user)) return forbidden(res, "This invite is not for you.");
    db.setInviteStatus(invite.id, "declined", user.id);
    res.json({ ok: true });
  });

  app.get("/contacts", requireAuth, (req, res) => {
    const user = (req as AuthedRequest).user;
    const unread = new Map(db.unreadCounts(user.id, Date.now()).map((row) => [row.from_user_id, Number(row.n)]));
    const prefs = new Map(db.listContactPrefs(user.id).map((row) => [row.contact_id, row]));
    const contacts = db.listFriendIds(user.id).flatMap((id) => {
      const friend = db.getUser(id);
      if (!friend || db.eitherBlocked(user, friend)) return [];
      return [publicContact(friend, hub.isOnline(friend.id), prefs.get(id), unread.get(id) ?? 0)];
    });
    res.json({ contacts });
  });

  app.patch("/contacts/:userId", requireAuth, (req, res) => {
    const user = (req as AuthedRequest).user;
    const otherId = req.params.userId;
    const other = db.getUser(otherId);
    if (!other || !db.areFriends(user.id, otherId)) return notFound(res, "Contact not found.");
    const nicknameRaw = req.body?.nickname;
    const nickname =
      nicknameRaw === undefined ? undefined : nicknameRaw === null ? null : String(nicknameRaw).trim().slice(0, 40) || null;
    const muted = typeof req.body?.muted === "boolean" ? req.body.muted : undefined;
    const favorite = typeof req.body?.favorite === "boolean" ? req.body.favorite : undefined;
    const pref = db.upsertContactPref(user.id, otherId, { nickname, muted, favorite });
    const unread = db.unreadCounts(user.id, Date.now()).find((row) => row.from_user_id === otherId)?.n ?? 0;
    res.json({ contact: publicContact(other, hub.isOnline(other.id), pref, unread) });
  });

  app.delete("/contacts/:userId", requireAuth, (req, res) => {
    const user = (req as AuthedRequest).user;
    const otherId = req.params.userId;
    if (!db.areFriends(user.id, otherId)) return notFound(res, "Contact not found.");
    db.removeFriendship(user.id, otherId);
    db.declinePendingBetween(user.id, otherId);
    res.json({ ok: true });
  });

  app.post("/contacts/:userId/block", requireAuth, (req, res) => {
    const user = (req as AuthedRequest).user;
    const other = db.getUser(req.params.userId);
    if (!other) return notFound(res, "Contact not found.");
    const phone = other.phone_e164 ?? `uid:${other.id}`;
    db.addBlock(user.id, other.id, phone, Date.now());
    db.removeFriendship(user.id, other.id);
    db.declinePendingBetween(user.id, other.id);
    res.json({ ok: true });
  });

  app.get("/blocks", requireAuth, (req, res) => {
    const user = (req as AuthedRequest).user;
    const blocks = db.listBlocks(user.id).map((block) => {
      const other = block.blocked_user_id ? db.getUser(block.blocked_user_id) : undefined;
      return {
        userId: block.blocked_user_id,
        phone: block.blocked_phone_e164.startsWith("uid:") ? null : block.blocked_phone_e164,
        displayName: other?.display_name ?? "Blocked contact",
      };
    });
    res.json({ blocks });
  });

  app.delete("/blocks/:userId", requireAuth, (req, res) => {
    db.removeBlock((req as AuthedRequest).user.id, req.params.userId);
    res.json({ ok: true });
  });

  app.post("/clips", requireAuth, async (req, res) => {
    const user = (req as AuthedRequest).user;
    const toUserId = String(req.body?.toUserId ?? "");
    const audio = String(req.body?.audio ?? "");
    const mime = typeof req.body?.mime === "string" ? req.body.mime : "audio/mp4";
    if (!isSupportedClipMime(mime)) return badRequest(res, "Audio must be M4A, MP4, or AAC.");
    const durationMs = Math.max(0, Math.min(20_000, Number(req.body?.durationMs ?? 0)));
    const nonce = typeof req.body?.clientNonce === "string" ? req.body.clientNonce.trim() : "";
    const stored = await storeAndNotifyClip(user.id, toUserId, audio, mime, durationMs, true, nonce);
    if ("error" in stored) return res.status(stored.status).json({ error: stored.error });
    res.status(stored.duplicate ? 200 : 201).json({ clip: stored.clip });
  });

  app.get("/clips/history", requireAuth, (req, res) => {
    const user = (req as AuthedRequest).user;
    const withUserId = String(req.query.withUserId ?? "");
    if (!withUserId) return badRequest(res, "withUserId is required.");
    if (!db.areFriends(user.id, withUserId) || db.eitherBlocked(user, db.getUser(withUserId)!)) {
      return forbidden(res, "Walkie-talkie is only available after both people accept.");
    }
    const clips = db.listHistory(user.id, withUserId, Date.now()).map((clip) => publicClip(clip));
    res.json({ clips });
  });

  app.get("/clips/inbox", requireAuth, (req, res) => {
    const user = (req as AuthedRequest).user;
    db.markInboxDelivered(user.id, Date.now());
    const clips = db.listInbox(user.id, Date.now()).map((clip) => publicClip(clip));
    res.json({ clips });
  });

  app.get("/clips/:id", requireAuth, (req, res) => {
    const clip = authorizedClip(req, res);
    if (!clip) return;
    res.json({ clip: publicClip(clip) });
  });

  app.get("/clips/:id/audio", requireAuth, (req, res) => {
    const clip = authorizedClip(req, res);
    if (!clip) return;
    if (clip.to_user_id === (req as AuthedRequest).user.id) {
      db.markClipDelivered(clip.id, Date.now());
    }
    try {
      const bytes = readFileSync(clip.path);
      res.setHeader("Content-Type", playbackContentType(clip.mime));
      res.send(bytes);
    } catch {
      notFound(res, "Clip expired.");
    }
  });

  app.post("/clips/:id/played", requireAuth, (req, res) => {
    const clip = authorizedClip(req, res);
    if (!clip) return;
    db.markClipPlayed(clip.id, Date.now());
    res.json({ ok: true });
  });

  app.use((err: unknown, _req: Request, res: Response, _next: NextFunction) => {
    console.error("[quickwalkietalkie] unhandled error", err);
    res.status(500).json({ error: "Something went wrong." });
  });

  const server = createServer(app);
  const hub = attachRealtime(server, config, db, async (fromUserId, toUserId, audio, mime, durationMs, clientNonce) => {
    if (!audio) return null;
    const stored = await storeAndNotifyClip(fromUserId, toUserId, audio, mime, durationMs, false, clientNonce ?? "");
    return "clip" in stored ? stored.clip.id : null;
  });

  const cleanup = setInterval(() => purgeExpiredClips(), 60_000);
  cleanup.unref();

  function requireAuth(req: Request, res: Response, next: NextFunction): void {
    const header = req.header("authorization") ?? "";
    const token = header.startsWith("Bearer ") ? header.slice(7) : "";
    void verifySession(config, db, token).then((session) => {
      if (!session) {
        unauthorized(res, "Sign in required.");
        return;
      }
      const user = db.getUser(session.userId);
      if (!user) {
        unauthorized(res, "Sign in required.");
        return;
      }
      (req as AuthedRequest).user = user;
      (req as AuthedRequest).jti = session.jti;
      next();
    });
  }

  async function issueOtp(phone: string, res: Response): Promise<void> {
    const now = Date.now();
    if (db.countRecentOtpRequests(phone, now - OTP_WINDOW_MS) >= OTP_MAX_REQUESTS) {
      res.status(429).json({ error: "Too many codes requested. Try again later." });
      return;
    }
    db.insertOtpRequest(phone, now);

    const reviewPhone = toE164(config.reviewPhone);
    const isReview = Boolean(reviewPhone && config.reviewOtp && phone === reviewPhone);
    const code = isReview ? config.reviewOtp : newOtpCode();
    db.insertOtp(newId(), phone, hashSecret(code, config.otpPepper), now + OTP_TTL_MS, now);

    if (!isReview) {
      await sendSms(config, phone, `Your Quick Walkie Talkie code is ${code}. It expires in 10 minutes.`);
    }

    const payload: Record<string, unknown> = { ok: true, phone, expiresInSec: OTP_TTL_MS / 1000 };
    if (config.devOtp || isReview) {
      if (config.devOtp) payload.devCode = code;
      console.log(`[quickwalkietalkie:otp:dev] ${phone} code=${code}`);
    }
    res.json(payload);
  }

  function consumeOtp(phone: string, code: string): boolean {
    const reviewPhone = toE164(config.reviewPhone);
    if (reviewPhone && config.reviewOtp && phone === reviewPhone && code === config.reviewOtp) {
      const open = db.latestOpenOtp(phone);
      if (open) db.consumeOtp(open.id);
      return true;
    }
    const row = db.latestOpenOtp(phone);
    if (!row || row.expires_at <= Date.now() || row.attempts >= OTP_MAX_ATTEMPTS) return false;
    db.bumpOtpAttempts(row.id);
    if (!safeEqualHex(row.code_hash, hashSecret(code, config.otpPepper))) return false;
    db.consumeOtp(row.id);
    return true;
  }

  async function storeAndNotifyClip(
    fromUserId: string,
    toUserId: string,
    audioBase64: string,
    mime: string,
    durationMs: number,
    notifyRealtime: boolean,
    clientNonce = "",
  ): Promise<{ clip: ReturnType<typeof publicClip>; duplicate?: boolean } | { error: string; status: number }> {
    const from = db.getUser(fromUserId);
    const to = db.getUser(toUserId);
    if (!from || !to) return { error: "Contact not found.", status: 404 };
    if (!db.areFriends(from.id, to.id) || db.eitherBlocked(from, to)) {
      return { error: "Walkie-talkie is only available after both people accept.", status: 403 };
    }
    if (clientNonce) {
      const existing = db.getClipByNonce(from.id, clientNonce);
      if (existing) return { clip: publicClip(existing), duplicate: true };
    }
    let bytes: Buffer;
    try {
      bytes = Buffer.from(audioBase64, "base64");
    } catch {
      return { error: "Invalid audio.", status: 400 };
    }
    if (!bytes.length || bytes.length > MAX_CLIP_BYTES) {
      return { error: "Audio clip is missing or too large.", status: 400 };
    }
    if (!isSupportedClipMime(mime)) {
      return { error: "Audio must be M4A, MP4, or AAC.", status: 400 };
    }

    const storedMime = normalizeClipMime(mime, bytes);
    const id = newId();
    const path = join(config.clipsDir, `${id}.m4a`);
    writeFileSync(path, bytes);
    const now = Date.now();
    db.insertClip({
      id,
      from_user_id: from.id,
      to_user_id: to.id,
      mime: storedMime,
      duration_ms: durationMs,
      path,
      created_at: now,
      expires_at: now + config.clipTtlMs,
      played_at: null,
      delivered_at: hub.isOnline(to.id) ? now : null,
      client_nonce: clientNonce || null,
    });

    if (notifyRealtime) {
      hub.send(to.id, {
        type: "clip_ready",
        clipId: id,
        fromUserId: from.id,
        fromName: from.display_name,
        durationMs,
      });
    }

    if (!db.isMuted(to.id, from.id)) {
      await sendPushToUser(config, db, to.id, {
        title: "Quick Walkie Talkie",
        body: `${from.display_name} sent you a walkie-talkie message`,
        data: { type: "clip", clipId: id, fromUserId: from.id, fromName: from.display_name },
      });
    }

    return { clip: publicClip(db.getClip(id)!) };
  }

  function authorizedClip(req: Request, res: Response) {
    const user = (req as AuthedRequest).user;
    const clip = db.getClip(req.params.id);
    if (!clip || clip.expires_at <= Date.now()) {
      notFound(res, "Clip expired.");
      return null;
    }
    if (clip.to_user_id !== user.id && clip.from_user_id !== user.id) {
      forbidden(res, "Clip not available.");
      return null;
    }
    return clip;
  }

  function purgeExpiredClips(): void {
    for (const clip of db.expiredClips(Date.now())) {
      safeUnlink(clip.path);
      db.deleteClip(clip.id);
    }
  }

  function publicInvite(invite: InviteRow, fromUser?: UserRow) {
    const sender = fromUser ?? db.getUser(invite.from_user_id);
    const recipient = invite.to_user_id ? db.getUser(invite.to_user_id) : db.getUserByPhone(invite.to_phone_e164);
    return {
      id: invite.id,
      status: invite.status,
      phone: invite.to_phone_e164,
      createdAt: invite.created_at,
      from: sender ? { id: sender.id, displayName: sender.display_name } : null,
      to: recipient ? { id: recipient.id, displayName: recipient.display_name } : null,
    };
  }

  return {
    app,
    server,
    db,
    config,
    hub,
    listen: (port = config.port, host = config.host) =>
      new Promise((resolve, reject) => {
        server.listen(port, host, () => {
          const address = server.address();
          resolve(typeof address === "object" && address ? address.port : port);
        });
        server.on("error", reject);
      }),
    close: () =>
      new Promise((resolve, reject) => {
        clearInterval(cleanup);
        hub.close();
        server.closeAllConnections();
        server.close((error) => {
          setTimeout(() => {
            db.close();
            if (error) reject(error);
            else resolve();
          }, 20);
        });
      }),
  };
}

function publicUser(user: UserRow) {
  return {
    id: user.id,
    displayName: user.display_name,
    phone: user.phone_e164,
    hasApple: Boolean(user.apple_sub),
    hasGoogle: Boolean(user.google_sub),
    needsPhone: !user.phone_e164,
  };
}

function publicContact(
  user: UserRow,
  online: boolean,
  pref?: { nickname: string | null; muted: number; favorite: number },
  unreadCount = 0,
) {
  return {
    id: user.id,
    displayName: pref?.nickname || user.display_name,
    legalName: user.display_name,
    nickname: pref?.nickname ?? null,
    phone: user.phone_e164,
    online,
    muted: Boolean(pref?.muted),
    favorite: Boolean(pref?.favorite),
    unreadCount,
  };
}

function publicClip(clip: {
  id: string;
  from_user_id: string;
  to_user_id: string;
  mime: string;
  duration_ms: number;
  created_at: number;
  expires_at: number;
  played_at?: number | null;
  delivered_at?: number | null;
}) {
  return {
    id: clip.id,
    fromUserId: clip.from_user_id,
    toUserId: clip.to_user_id,
    mime: clip.mime,
    durationMs: clip.duration_ms,
    createdAt: clip.created_at,
    expiresAt: clip.expires_at,
    playedAt: clip.played_at ?? null,
    deliveredAt: clip.delivered_at ?? null,
  };
}

function defaultName(phone: string): string {
  return `Walkie ${phone.slice(-4)}`;
}

function isInviteRecipient(invite: InviteRow, user: UserRow): boolean {
  return invite.to_user_id === user.id || (!invite.to_user_id && Boolean(user.phone_e164) && invite.to_phone_e164 === user.phone_e164);
}

function safeUnlink(path: string): void {
  try {
    unlinkSync(path);
  } catch {
    // Clip file may already be gone.
  }
}

function badRequest(res: Response, error: string): void {
  res.status(400).json({ error });
}
function unauthorized(res: Response, error: string): void {
  res.status(401).json({ error });
}
function forbidden(res: Response, error: string): void {
  res.status(403).json({ error });
}
function notFound(res: Response, error: string): void {
  res.status(404).json({ error });
}
function conflict(res: Response, error: string): void {
  res.status(409).json({ error });
}
