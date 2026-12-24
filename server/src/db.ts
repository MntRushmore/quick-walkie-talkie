import { mkdirSync } from "node:fs";
import { dirname } from "node:path";
import { createClient, type Client, type InValue, type Row } from "@libsql/client";

export type UserRow = {
  id: string;
  apple_sub: string | null;
  google_sub: string | null;
  phone_e164: string | null;
  display_name: string;
  created_at: number;
};

export type InviteRow = {
  id: string;
  from_user_id: string;
  to_user_id: string | null;
  to_phone_e164: string;
  status: "pending" | "accepted" | "declined";
  created_at: number;
};

export type DevicePlatform = "ios" | "ipados" | "watchos" | "android";

export type DeviceRow = {
  user_id: string;
  apns_token: string;
  platform: DevicePlatform;
  updated_at: number;
};

export type ClipRow = {
  id: string;
  from_user_id: string;
  to_user_id: string;
  mime: string;
  duration_ms: number;
  path: string;
  created_at: number;
  expires_at: number;
  played_at: number | null;
  delivered_at: number | null;
  client_nonce: string | null;
  audio_expires_at?: number | null;
  has_audio?: number | null;
};

export type ContactPrefRow = {
  user_id: string;
  contact_id: string;
  nickname: string | null;
  muted: number;
  favorite: number;
};

const SCHEMA = `

CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  apple_sub TEXT UNIQUE,
  google_sub TEXT UNIQUE,
  phone_e164 TEXT UNIQUE,
  display_name TEXT NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS sessions (
  jti TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  expires_at INTEGER NOT NULL,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS otp_codes (
  id TEXT PRIMARY KEY,
  phone_e164 TEXT NOT NULL,
  code_hash TEXT NOT NULL,
  expires_at INTEGER NOT NULL,
  attempts INTEGER NOT NULL DEFAULT 0,
  consumed INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS otp_requests (
  phone_e164 TEXT NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS invites (
  id TEXT PRIMARY KEY,
  from_user_id TEXT NOT NULL,
  to_user_id TEXT,
  to_phone_e164 TEXT NOT NULL,
  status TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  FOREIGN KEY (from_user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS friendships (
  user_a TEXT NOT NULL,
  user_b TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (user_a, user_b),
  FOREIGN KEY (user_a) REFERENCES users(id) ON DELETE CASCADE,
  FOREIGN KEY (user_b) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS blocks (
  user_id TEXT NOT NULL,
  blocked_user_id TEXT,
  blocked_phone_e164 TEXT,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (user_id, blocked_phone_e164),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS devices (
  user_id TEXT NOT NULL,
  apns_token TEXT NOT NULL,
  platform TEXT NOT NULL DEFAULT 'watchos',
  updated_at INTEGER NOT NULL,
  PRIMARY KEY (user_id, apns_token),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS voice_clips (
  id TEXT PRIMARY KEY,
  from_user_id TEXT NOT NULL,
  to_user_id TEXT NOT NULL,
  mime TEXT NOT NULL,
  duration_ms INTEGER NOT NULL,
  path TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  played_at INTEGER,
  delivered_at INTEGER,
  client_nonce TEXT,
  audio BLOB,
  audio_expires_at INTEGER,
  FOREIGN KEY (from_user_id) REFERENCES users(id) ON DELETE CASCADE,
  FOREIGN KEY (to_user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS contact_prefs (
  user_id TEXT NOT NULL,
  contact_id TEXT NOT NULL,
  nickname TEXT,
  muted INTEGER NOT NULL DEFAULT 0,
  favorite INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, contact_id),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  FOREIGN KEY (contact_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_otp_phone ON otp_codes(phone_e164, created_at);
CREATE INDEX IF NOT EXISTS idx_invites_to_user ON invites(to_user_id, status);
CREATE INDEX IF NOT EXISTS idx_invites_to_phone ON invites(to_phone_e164, status);
CREATE INDEX IF NOT EXISTS idx_clips_to ON voice_clips(to_user_id, expires_at);
CREATE INDEX IF NOT EXISTS idx_clips_nonce ON voice_clips(from_user_id, client_nonce);
`;

export type WalkieDbOptions = {
  /** Local SQLite file path (used when no remote URL is configured). */
  path: string;
  /** libsql:// or https:// URL of a Turso database. */
  url?: string;
  authToken?: string;
};

export class WalkieDb {
  readonly client: Client;
  readonly remote: boolean;
  private closed = false;
  readonly ready: Promise<void>;

  constructor(options: string | WalkieDbOptions) {
    const opts: WalkieDbOptions = typeof options === "string" ? { path: options } : options;
    const url = opts.url?.trim();
    this.remote = Boolean(url && !url.startsWith("file:"));
    if (url) {
      this.client = createClient({ url, authToken: opts.authToken || undefined });
    } else {
      if (opts.path !== ":memory:") {
        mkdirSync(dirname(opts.path), { recursive: true });
      }
      this.client = createClient({ url: opts.path === ":memory:" ? ":memory:" : `file:${opts.path}` });
    }
    this.ready = this.init();
    // Surface init errors on first query rather than as an unhandled rejection.
    this.ready.catch(() => undefined);
  }

  private async init(): Promise<void> {
    if (!this.remote) {
      await this.client.execute("PRAGMA foreign_keys = ON");
      try {
        await this.client.execute("PRAGMA journal_mode = WAL");
      } catch {
        // WAL is unavailable for in-memory databases.
      }
    }
    for (const statement of splitStatements(SCHEMA)) {
      await this.client.execute(statement);
    }
    await this.migrate();
  }

  private async exec(sql: string): Promise<void> {
    for (const statement of splitStatements(sql)) {
      await this.client.execute(statement);
    }
  }

  private async get<T>(sql: string, args: InValue[]): Promise<T | undefined> {
    const result = await this.client.execute({ sql, args });
    const row = result.rows[0];
    return row ? (normalizeRow(row) as T) : undefined;
  }

  private async all<T>(sql: string, args: InValue[]): Promise<T[]> {
    const result = await this.client.execute({ sql, args });
    return result.rows.map((row) => normalizeRow(row) as T);
  }

  private async run(sql: string, args: InValue[]): Promise<void> {
    await this.client.execute({ sql, args });
  }

  private async migrate(): Promise<void> {
    const deviceColumns = await this.all<{ name: string }>("PRAGMA table_info(devices)", []);
    if (!deviceColumns.some((column) => column.name === "platform")) {
      await this.exec("ALTER TABLE devices ADD COLUMN platform TEXT NOT NULL DEFAULT 'watchos'");
    }
    const userColumns = await this.all<{ name: string }>("PRAGMA table_info(users)", []);
    if (!userColumns.some((column) => column.name === "google_sub")) {
      await this.exec("ALTER TABLE users ADD COLUMN google_sub TEXT");
      await this.exec("CREATE UNIQUE INDEX IF NOT EXISTS idx_users_google_sub ON users(google_sub)");
    }
    const clipColumns = await this.all<{ name: string }>("PRAGMA table_info(voice_clips)", []);
    if (!clipColumns.some((column) => column.name === "delivered_at")) {
      await this.exec("ALTER TABLE voice_clips ADD COLUMN delivered_at INTEGER");
    }
    if (!clipColumns.some((column) => column.name === "client_nonce")) {
      await this.exec("ALTER TABLE voice_clips ADD COLUMN client_nonce TEXT");
      await this.exec("CREATE INDEX IF NOT EXISTS idx_clips_nonce ON voice_clips(from_user_id, client_nonce)");
    }
    const clipColumnsAfter = await this.all<{ name: string }>("PRAGMA table_info(voice_clips)", []);
    if (!clipColumnsAfter.some((column) => column.name === "audio")) {
      await this.exec("ALTER TABLE voice_clips ADD COLUMN audio BLOB");
    }
    if (!clipColumnsAfter.some((column) => column.name === "audio_expires_at")) {
      await this.exec("ALTER TABLE voice_clips ADD COLUMN audio_expires_at INTEGER");
    }
    await this.exec(`
      CREATE TABLE IF NOT EXISTS contact_prefs (
        user_id TEXT NOT NULL,
        contact_id TEXT NOT NULL,
        nickname TEXT,
        muted INTEGER NOT NULL DEFAULT 0,
        favorite INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (user_id, contact_id),
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY (contact_id) REFERENCES users(id) ON DELETE CASCADE
      );
    `);
  }

  async close(): Promise<void> {
    if (this.closed) return;
    this.closed = true;
    this.client.close();
  }

  get isClosed(): boolean {
    return this.closed;
  }

  async getUser(id: string): Promise<UserRow | undefined> {
    return await this.get<UserRow>("SELECT * FROM users WHERE id = ?", [id]);
  }

  async getUserByPhone(phone: string): Promise<UserRow | undefined> {
    return await this.get<UserRow>("SELECT * FROM users WHERE phone_e164 = ?", [phone]);
  }

  async getUserByAppleSub(sub: string): Promise<UserRow | undefined> {
    return await this.get<UserRow>("SELECT * FROM users WHERE apple_sub = ?", [sub]);
  }

  async getUserByGoogleSub(sub: string): Promise<UserRow | undefined> {
    return await this.get<UserRow>("SELECT * FROM users WHERE google_sub = ?", [sub]);
  }

  async insertUser(user: UserRow): Promise<void> {
    await this.run("INSERT INTO users (id, apple_sub, google_sub, phone_e164, display_name, created_at) VALUES (?, ?, ?, ?, ?, ?)", [user.id, user.apple_sub, user.google_sub ?? null, user.phone_e164, user.display_name, user.created_at]);
  }

  async updateUser(
    id: string,
    patch: Partial<Pick<UserRow, "apple_sub" | "google_sub" | "phone_e164" | "display_name">>,
  ): Promise<void> {
    const current = await this.getUser(id);
    if (!current) return;
    await this.run("UPDATE users SET apple_sub = ?, google_sub = ?, phone_e164 = ?, display_name = ? WHERE id = ?", [patch.apple_sub === undefined ? current.apple_sub : patch.apple_sub,
        patch.google_sub === undefined ? current.google_sub : patch.google_sub,
        patch.phone_e164 === undefined ? current.phone_e164 : patch.phone_e164,
        patch.display_name === undefined ? current.display_name : patch.display_name,
        id,]);
  }

  async listClipsForUser(userId: string): Promise<ClipRow[]> {
    return await this.all<ClipRow>("SELECT * FROM voice_clips WHERE from_user_id = ? OR to_user_id = ?", [userId, userId]);
  }

  async deleteUser(id: string): Promise<void> {
    const user = await this.getUser(id);
    await this.run("DELETE FROM sessions WHERE user_id = ?", [id]);
    await this.run("DELETE FROM devices WHERE user_id = ?", [id]);
    await this.run("DELETE FROM friendships WHERE user_a = ? OR user_b = ?", [id, id]);
    await this.run("DELETE FROM invites WHERE from_user_id = ? OR to_user_id = ?", [id, id]);
    if (user?.phone_e164) {
      await this.run("DELETE FROM invites WHERE to_phone_e164 = ?", [user.phone_e164]);
      await this.run("DELETE FROM otp_codes WHERE phone_e164 = ?", [user.phone_e164]);
    }
    await this.run("DELETE FROM blocks WHERE user_id = ? OR blocked_user_id = ?", [id, id]);
    await this.run("DELETE FROM contact_prefs WHERE user_id = ? OR contact_id = ?", [id, id]);
    await this.run("DELETE FROM voice_clips WHERE from_user_id = ? OR to_user_id = ?", [id, id]);
    await this.run("DELETE FROM users WHERE id = ?", [id]);
  }

  async insertSession(jti: string, userId: string, expiresAt: number): Promise<void> {
    await this.run("INSERT INTO sessions (jti, user_id, expires_at) VALUES (?, ?, ?)", [jti, userId, expiresAt]);
  }

  async getSession(jti: string): Promise<{ jti: string; user_id: string; expires_at: number } | undefined> {
    return await this.get<{ jti: string; user_id: string; expires_at: number }>("SELECT * FROM sessions WHERE jti = ?", [jti]);
  }

  async deleteSession(jti: string): Promise<void> {
    await this.run("DELETE FROM sessions WHERE jti = ?", [jti]);
  }

  async deleteSessionsForUser(userId: string): Promise<void> {
    await this.run("DELETE FROM sessions WHERE user_id = ?", [userId]);
  }

  async countRecentOtpRequests(phone: string, since: number): Promise<number> {
    const row = await this.get<{ n: number }>("SELECT COUNT(*) AS n FROM otp_requests WHERE phone_e164 = ? AND created_at >= ?", [phone, since]);
    return Number(row?.n ?? 0);
  }

  async insertOtpRequest(phone: string, createdAt: number): Promise<void> {
    await this.run("INSERT INTO otp_requests (phone_e164, created_at) VALUES (?, ?)", [phone, createdAt]);
  }

  async insertOtp(id: string, phone: string, codeHash: string, expiresAt: number, createdAt: number): Promise<void> {
    await this.run("INSERT INTO otp_codes (id, phone_e164, code_hash, expires_at, attempts, consumed, created_at) VALUES (?, ?, ?, ?, 0, 0, ?)", [id, phone, codeHash, expiresAt, createdAt]);
  }

  async latestOpenOtp(phone: string): Promise<{ id: string; phone_e164: string; code_hash: string; expires_at: number; attempts: number; consumed: number } | undefined> {
    return await this.get<{ id: string; phone_e164: string; code_hash: string; expires_at: number; attempts: number; consumed: number }>("SELECT * FROM otp_codes WHERE phone_e164 = ? AND consumed = 0 ORDER BY created_at DESC LIMIT 1", [phone]);
  }

  async bumpOtpAttempts(id: string): Promise<void> {
    await this.run("UPDATE otp_codes SET attempts = attempts + 1 WHERE id = ?", [id]);
  }

  async consumeOtp(id: string): Promise<void> {
    await this.run("UPDATE otp_codes SET consumed = 1 WHERE id = ?", [id]);
  }

  async insertInvite(invite: InviteRow): Promise<void> {
    await this.run("INSERT INTO invites (id, from_user_id, to_user_id, to_phone_e164, status, created_at) VALUES (?, ?, ?, ?, ?, ?)", [invite.id, invite.from_user_id, invite.to_user_id, invite.to_phone_e164, invite.status, invite.created_at]);
  }

  async getInvite(id: string): Promise<InviteRow | undefined> {
    return await this.get<InviteRow>("SELECT * FROM invites WHERE id = ?", [id]);
  }

  async pendingInviteBetween(fromUserId: string, phone: string): Promise<InviteRow | undefined> {
    return await this.get<InviteRow>("SELECT * FROM invites WHERE from_user_id = ? AND to_phone_e164 = ? AND status = 'pending' LIMIT 1", [fromUserId, phone]);
  }

  async attachInvitesToUser(userId: string, phone: string): Promise<void> {
    await this.run("UPDATE invites SET to_user_id = ? WHERE to_phone_e164 = ? AND to_user_id IS NULL AND status = 'pending'", [userId, phone]);
  }

  async listIncomingInvites(userId: string, phone: string | null): Promise<InviteRow[]> {
    if (phone) {
      return await this.all<InviteRow>(`SELECT * FROM invites
           WHERE status = 'pending' AND (to_user_id = ? OR (to_user_id IS NULL AND to_phone_e164 = ?))
           ORDER BY created_at DESC`, [userId, phone]);
    }
    return await this.all<InviteRow>("SELECT * FROM invites WHERE status = 'pending' AND to_user_id = ? ORDER BY created_at DESC", [userId]);
  }

  async listOutgoingInvites(userId: string): Promise<InviteRow[]> {
    return await this.all<InviteRow>("SELECT * FROM invites WHERE status = 'pending' AND from_user_id = ? ORDER BY created_at DESC", [userId]);
  }

  async setInviteStatus(id: string, status: InviteRow["status"], toUserId?: string): Promise<void> {
    if (toUserId) {
      await this.run("UPDATE invites SET status = ?, to_user_id = ? WHERE id = ?", [status, toUserId, id]);
    } else {
      await this.run("UPDATE invites SET status = ? WHERE id = ?", [status, id]);
    }
  }

  async declinePendingBetween(userId: string, otherId: string): Promise<void> {
    await this.run(`UPDATE invites SET status = 'declined'
         WHERE status = 'pending' AND (
           (from_user_id = ? AND to_user_id = ?) OR (from_user_id = ? AND to_user_id = ?)
         )`, [userId, otherId, otherId, userId]);
  }

  async areFriends(a: string, b: string): Promise<boolean> {
    const [userA, userB] = orderedPair(a, b);
    const row = await this.get<{ ok: number }>("SELECT 1 AS ok FROM friendships WHERE user_a = ? AND user_b = ?", [userA, userB]);
    return Boolean(row);
  }

  async addFriendship(a: string, b: string, createdAt: number): Promise<void> {
    const [userA, userB] = orderedPair(a, b);
    await this.run("INSERT OR IGNORE INTO friendships (user_a, user_b, created_at) VALUES (?, ?, ?)", [userA, userB, createdAt]);
  }

  async removeFriendship(a: string, b: string): Promise<void> {
    const [userA, userB] = orderedPair(a, b);
    await this.run("DELETE FROM friendships WHERE user_a = ? AND user_b = ?", [userA, userB]);
  }

  async listFriendIds(userId: string): Promise<string[]> {
    if (this.closed) return [];
    const rows = await this.all<{ user_a: string; user_b: string }>("SELECT user_a, user_b FROM friendships WHERE user_a = ? OR user_b = ?", [userId, userId]);
    return rows.map((row) => (row.user_a === userId ? row.user_b : row.user_a));
  }

  async isBlocked(userId: string, otherId: string | null, phone: string | null): Promise<boolean> {
    if (otherId) {
      const row = await this.get<{ ok: number }>("SELECT 1 AS ok FROM blocks WHERE user_id = ? AND blocked_user_id = ?", [userId, otherId]);
      if (row) return true;
    }
    if (phone) {
      const row = await this.get<{ ok: number }>("SELECT 1 AS ok FROM blocks WHERE user_id = ? AND blocked_phone_e164 = ?", [userId, phone]);
      if (row) return true;
    }
    return false;
  }

  async eitherBlocked(a: UserRow, b: UserRow): Promise<boolean> {
    return (
      await this.isBlocked(a.id, b.id, b.phone_e164) ||
      await this.isBlocked(b.id, a.id, a.phone_e164)
    );
  }

  async addBlock(userId: string, blockedUserId: string | null, phone: string, createdAt: number): Promise<void> {
    await this.run("INSERT OR REPLACE INTO blocks (user_id, blocked_user_id, blocked_phone_e164, created_at) VALUES (?, ?, ?, ?)", [userId, blockedUserId, phone, createdAt]);
  }

  async removeBlock(userId: string, blockedUserId: string): Promise<void> {
    await this.run("DELETE FROM blocks WHERE user_id = ? AND blocked_user_id = ?", [userId, blockedUserId]);
  }

  async listBlocks(userId: string): Promise<{ blocked_user_id: string | null; blocked_phone_e164: string; created_at: number }[]> {
    return await this.all<{ blocked_user_id: string | null; blocked_phone_e164: string; created_at: number }>("SELECT blocked_user_id, blocked_phone_e164, created_at FROM blocks WHERE user_id = ? ORDER BY created_at DESC", [userId]);
  }

  async upsertDevice(userId: string, token: string, updatedAt: number, platform: DevicePlatform = "watchos"): Promise<void> {
    await this.run(`INSERT INTO devices (user_id, apns_token, platform, updated_at) VALUES (?, ?, ?, ?)
         ON CONFLICT(user_id, apns_token) DO UPDATE SET platform = excluded.platform, updated_at = excluded.updated_at`, [userId, token, platform, updatedAt]);
  }

  async listDeviceTokens(userId: string): Promise<string[]> {
    return (await this.listDevices(userId)).map((row) => row.apns_token);
  }

  async listDevices(userId: string): Promise<DeviceRow[]> {
    return await this.all<DeviceRow>("SELECT user_id, apns_token, platform, updated_at FROM devices WHERE user_id = ?", [userId]);
  }

  async insertClip(clip: ClipRow, audio?: Uint8Array | null): Promise<void> {
    await this.run(
      `INSERT INTO voice_clips
       (id, from_user_id, to_user_id, mime, duration_ms, path, created_at, expires_at, played_at, delivered_at, client_nonce, audio, audio_expires_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        clip.id,
        clip.from_user_id,
        clip.to_user_id,
        clip.mime,
        clip.duration_ms,
        clip.path,
        clip.created_at,
        clip.expires_at,
        clip.played_at,
        clip.delivered_at ?? null,
        clip.client_nonce ?? null,
        audio ? audio : null,
        clip.audio_expires_at ?? clip.expires_at,
      ],
    );
  }

  /** Audio bytes stored in the database, or null if they were dropped or never stored. */
  async getClipAudio(id: string): Promise<Uint8Array | null> {
    await this.ready;
    const result = await this.client.execute({ sql: "SELECT audio FROM voice_clips WHERE id = ?", args: [id] });
    const value = result.rows[0]?.audio as unknown;
    if (value == null) return null;
    if (value instanceof ArrayBuffer) return new Uint8Array(value);
    if (value instanceof Uint8Array) return value;
    if (ArrayBuffer.isView(value)) {
      const view = value as ArrayBufferView;
      return new Uint8Array(view.buffer, view.byteOffset, view.byteLength);
    }
    return null;
  }

  async getClipByNonce(fromUserId: string, nonce: string): Promise<ClipRow | undefined> {
    if (!nonce) return undefined;
    return await this.get<ClipRow>("SELECT * FROM voice_clips WHERE from_user_id = ? AND client_nonce = ? LIMIT 1", [fromUserId, nonce]);
  }

  async getClip(id: string): Promise<ClipRow | undefined> {
    return await this.get<ClipRow>("SELECT * FROM voice_clips WHERE id = ?", [id]);
  }

  async listInbox(userId: string, now: number): Promise<ClipRow[]> {
    return await this.all<ClipRow>("SELECT * FROM voice_clips WHERE to_user_id = ? AND expires_at > ? AND played_at IS NULL ORDER BY created_at DESC", [userId, now]);
  }

  async listHistory(userId: string, otherId: string, _now: number, limit = 200): Promise<ClipRow[]> {
    return await this.all<ClipRow>(
      `SELECT id, from_user_id, to_user_id, mime, duration_ms, path, created_at, expires_at, played_at, delivered_at, client_nonce,
              COALESCE(audio_expires_at, expires_at) AS audio_expires_at,
              CASE WHEN audio IS NOT NULL THEN 1 ELSE 0 END AS has_audio
       FROM voice_clips
       WHERE (from_user_id = ? AND to_user_id = ?) OR (from_user_id = ? AND to_user_id = ?)
       ORDER BY created_at DESC
       LIMIT ?`,
      [userId, otherId, otherId, userId, limit],
    );
  }

  async markClipPlayed(id: string, playedAt: number): Promise<void> {
    await this.run("UPDATE voice_clips SET played_at = ?, delivered_at = COALESCE(delivered_at, ?) WHERE id = ?", [playedAt, playedAt, id]);
  }

  async markClipDelivered(id: string, deliveredAt: number): Promise<void> {
    await this.run("UPDATE voice_clips SET delivered_at = COALESCE(delivered_at, ?) WHERE id = ?", [deliveredAt, id]);
  }

  async markInboxDelivered(userId: string, deliveredAt: number): Promise<void> {
    await this.run("UPDATE voice_clips SET delivered_at = COALESCE(delivered_at, ?) WHERE to_user_id = ? AND delivered_at IS NULL", [deliveredAt, userId]);
  }

  async unreadCounts(userId: string, now: number): Promise<{ from_user_id: string; n: number }[]> {
    return await this.all<{ from_user_id: string; n: number }>(`SELECT from_user_id, COUNT(*) AS n FROM voice_clips
         WHERE to_user_id = ? AND expires_at > ? AND played_at IS NULL
         GROUP BY from_user_id`, [userId, now]);
  }

  async getContactPref(userId: string, contactId: string): Promise<ContactPrefRow | undefined> {
    return await this.get<ContactPrefRow>("SELECT user_id, contact_id, nickname, muted, favorite FROM contact_prefs WHERE user_id = ? AND contact_id = ?", [userId, contactId]);
  }

  async listContactPrefs(userId: string): Promise<ContactPrefRow[]> {
    return await this.all<ContactPrefRow>("SELECT user_id, contact_id, nickname, muted, favorite FROM contact_prefs WHERE user_id = ?", [userId]);
  }

  async upsertContactPref(
    userId: string,
    contactId: string,
    patch: { nickname?: string | null; muted?: boolean; favorite?: boolean },
  ): Promise<ContactPrefRow> {
    const current = await this.getContactPref(userId, contactId);
    const nickname = patch.nickname === undefined ? (current?.nickname ?? null) : patch.nickname;
    const muted = patch.muted === undefined ? Boolean(current?.muted) : patch.muted;
    const favorite = patch.favorite === undefined ? Boolean(current?.favorite) : patch.favorite;
    if (favorite) {
      await this.run("UPDATE contact_prefs SET favorite = 0 WHERE user_id = ?", [userId]);
    }
    await this.run(`INSERT INTO contact_prefs (user_id, contact_id, nickname, muted, favorite)
         VALUES (?, ?, ?, ?, ?)
         ON CONFLICT(user_id, contact_id) DO UPDATE SET
           nickname = excluded.nickname,
           muted = excluded.muted,
           favorite = excluded.favorite`, [userId, contactId, nickname, muted ? 1 : 0, favorite ? 1 : 0]);
    return (await this.getContactPref(userId, contactId))!;
  }

  async isMuted(userId: string, contactId: string): Promise<boolean> {
    return Boolean((await this.getContactPref(userId, contactId))?.muted);
  }

  /** Drop audio bytes (not the message rows) once the audio retention window has passed. */
  async dropExpiredAudio(now: number): Promise<void> {
    await this.run(
      "UPDATE voice_clips SET audio = NULL WHERE audio IS NOT NULL AND COALESCE(audio_expires_at, expires_at) <= ?",
      [now],
    );
  }

  /** Keep audio only for the newest `keep` messages in each conversation. */
  async dropAudioBeyondCap(keep: number): Promise<void> {
    if (keep <= 0) return;
    const pairs = await this.all<{ a: string; b: string }>(
      "SELECT MIN(from_user_id, to_user_id) AS a, MAX(from_user_id, to_user_id) AS b FROM voice_clips WHERE audio IS NOT NULL GROUP BY a, b",
      [],
    );
    for (const pair of pairs) {
      await this.run(
        `UPDATE voice_clips SET audio = NULL
         WHERE audio IS NOT NULL
           AND MIN(from_user_id, to_user_id) = ? AND MAX(from_user_id, to_user_id) = ?
           AND id NOT IN (
             SELECT id FROM voice_clips
             WHERE MIN(from_user_id, to_user_id) = ? AND MAX(from_user_id, to_user_id) = ?
             ORDER BY created_at DESC LIMIT ?
           )`,
        [pair.a, pair.b, pair.a, pair.b, keep],
      );
    }
  }

  async deleteClip(id: string): Promise<void> {
    await this.run("DELETE FROM voice_clips WHERE id = ?", [id]);
  }
}

export function orderedPair(a: string, b: string): [string, string] {
  return a < b ? [a, b] : [b, a];
}

function splitStatements(sql: string): string[] {
  return sql
    .split(";")
    .map((part) => part.trim())
    .filter((part) => part.length > 0 && !part.toUpperCase().startsWith("PRAGMA"));
}

/** Convert libsql rows to plain objects, turning 64-bit integers into JS numbers. */
function normalizeRow(row: Row): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const key of Object.keys(row)) {
    const value = (row as Record<string, unknown>)[key];
    out[key] = typeof value === "bigint" ? Number(value) : value;
  }
  return out;
}
