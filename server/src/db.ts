import { mkdirSync } from "node:fs";
import { dirname } from "node:path";
import Database from "better-sqlite3";

export type UserRow = {
  id: string;
  apple_sub: string | null;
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
};

const SCHEMA = `
PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;

CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  apple_sub TEXT UNIQUE,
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
  FOREIGN KEY (from_user_id) REFERENCES users(id) ON DELETE CASCADE,
  FOREIGN KEY (to_user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_otp_phone ON otp_codes(phone_e164, created_at);
CREATE INDEX IF NOT EXISTS idx_invites_to_user ON invites(to_user_id, status);
CREATE INDEX IF NOT EXISTS idx_invites_to_phone ON invites(to_phone_e164, status);
CREATE INDEX IF NOT EXISTS idx_clips_to ON voice_clips(to_user_id, expires_at);
`;

export class WalkieDb {
  readonly sqlite: Database.Database;
  private closed = false;

  constructor(path: string) {
    if (path !== ":memory:") {
      mkdirSync(dirname(path), { recursive: true });
    }
    this.sqlite = new Database(path);
    this.sqlite.exec(SCHEMA);
    this.migrate();
  }

  private migrate(): void {
    const columns = this.sqlite.prepare("PRAGMA table_info(devices)").all() as { name: string }[];
    if (!columns.some((column) => column.name === "platform")) {
      this.sqlite.exec("ALTER TABLE devices ADD COLUMN platform TEXT NOT NULL DEFAULT 'watchos'");
    }
  }

  close(): void {
    if (this.closed) return;
    this.closed = true;
    this.sqlite.close();
  }

  get isClosed(): boolean {
    return this.closed;
  }

  getUser(id: string): UserRow | undefined {
    return this.sqlite.prepare("SELECT * FROM users WHERE id = ?").get(id) as UserRow | undefined;
  }

  getUserByPhone(phone: string): UserRow | undefined {
    return this.sqlite.prepare("SELECT * FROM users WHERE phone_e164 = ?").get(phone) as UserRow | undefined;
  }

  getUserByAppleSub(sub: string): UserRow | undefined {
    return this.sqlite.prepare("SELECT * FROM users WHERE apple_sub = ?").get(sub) as UserRow | undefined;
  }

  insertUser(user: UserRow): void {
    this.sqlite
      .prepare(
        "INSERT INTO users (id, apple_sub, phone_e164, display_name, created_at) VALUES (?, ?, ?, ?, ?)",
      )
      .run(user.id, user.apple_sub, user.phone_e164, user.display_name, user.created_at);
  }

  updateUser(
    id: string,
    patch: Partial<Pick<UserRow, "apple_sub" | "phone_e164" | "display_name">>,
  ): void {
    const current = this.getUser(id);
    if (!current) return;
    this.sqlite
      .prepare("UPDATE users SET apple_sub = ?, phone_e164 = ?, display_name = ? WHERE id = ?")
      .run(
        patch.apple_sub === undefined ? current.apple_sub : patch.apple_sub,
        patch.phone_e164 === undefined ? current.phone_e164 : patch.phone_e164,
        patch.display_name === undefined ? current.display_name : patch.display_name,
        id,
      );
  }

  listClipsForUser(userId: string): ClipRow[] {
    return this.sqlite
      .prepare("SELECT * FROM voice_clips WHERE from_user_id = ? OR to_user_id = ?")
      .all(userId, userId) as ClipRow[];
  }

  deleteUser(id: string): void {
    const user = this.getUser(id);
    this.sqlite.prepare("DELETE FROM sessions WHERE user_id = ?").run(id);
    this.sqlite.prepare("DELETE FROM devices WHERE user_id = ?").run(id);
    this.sqlite.prepare("DELETE FROM friendships WHERE user_a = ? OR user_b = ?").run(id, id);
    this.sqlite.prepare("DELETE FROM invites WHERE from_user_id = ? OR to_user_id = ?").run(id, id);
    if (user?.phone_e164) {
      this.sqlite.prepare("DELETE FROM invites WHERE to_phone_e164 = ?").run(user.phone_e164);
      this.sqlite.prepare("DELETE FROM otp_codes WHERE phone_e164 = ?").run(user.phone_e164);
    }
    this.sqlite.prepare("DELETE FROM blocks WHERE user_id = ? OR blocked_user_id = ?").run(id, id);
    this.sqlite.prepare("DELETE FROM voice_clips WHERE from_user_id = ? OR to_user_id = ?").run(id, id);
    this.sqlite.prepare("DELETE FROM users WHERE id = ?").run(id);
  }

  insertSession(jti: string, userId: string, expiresAt: number): void {
    this.sqlite
      .prepare("INSERT INTO sessions (jti, user_id, expires_at) VALUES (?, ?, ?)")
      .run(jti, userId, expiresAt);
  }

  getSession(jti: string): { jti: string; user_id: string; expires_at: number } | undefined {
    return this.sqlite.prepare("SELECT * FROM sessions WHERE jti = ?").get(jti) as
      | { jti: string; user_id: string; expires_at: number }
      | undefined;
  }

  deleteSession(jti: string): void {
    this.sqlite.prepare("DELETE FROM sessions WHERE jti = ?").run(jti);
  }

  deleteSessionsForUser(userId: string): void {
    this.sqlite.prepare("DELETE FROM sessions WHERE user_id = ?").run(userId);
  }

  countRecentOtpRequests(phone: string, since: number): number {
    const row = this.sqlite
      .prepare("SELECT COUNT(*) AS n FROM otp_requests WHERE phone_e164 = ? AND created_at >= ?")
      .get(phone, since) as { n: number };
    return Number(row.n);
  }

  insertOtpRequest(phone: string, createdAt: number): void {
    this.sqlite.prepare("INSERT INTO otp_requests (phone_e164, created_at) VALUES (?, ?)").run(phone, createdAt);
  }

  insertOtp(id: string, phone: string, codeHash: string, expiresAt: number, createdAt: number): void {
    this.sqlite
      .prepare(
        "INSERT INTO otp_codes (id, phone_e164, code_hash, expires_at, attempts, consumed, created_at) VALUES (?, ?, ?, ?, 0, 0, ?)",
      )
      .run(id, phone, codeHash, expiresAt, createdAt);
  }

  latestOpenOtp(phone: string):
    | { id: string; phone_e164: string; code_hash: string; expires_at: number; attempts: number; consumed: number }
    | undefined {
    return this.sqlite
      .prepare(
        "SELECT * FROM otp_codes WHERE phone_e164 = ? AND consumed = 0 ORDER BY created_at DESC LIMIT 1",
      )
      .get(phone) as
      | { id: string; phone_e164: string; code_hash: string; expires_at: number; attempts: number; consumed: number }
      | undefined;
  }

  bumpOtpAttempts(id: string): void {
    this.sqlite.prepare("UPDATE otp_codes SET attempts = attempts + 1 WHERE id = ?").run(id);
  }

  consumeOtp(id: string): void {
    this.sqlite.prepare("UPDATE otp_codes SET consumed = 1 WHERE id = ?").run(id);
  }

  insertInvite(invite: InviteRow): void {
    this.sqlite
      .prepare(
        "INSERT INTO invites (id, from_user_id, to_user_id, to_phone_e164, status, created_at) VALUES (?, ?, ?, ?, ?, ?)",
      )
      .run(invite.id, invite.from_user_id, invite.to_user_id, invite.to_phone_e164, invite.status, invite.created_at);
  }

  getInvite(id: string): InviteRow | undefined {
    return this.sqlite.prepare("SELECT * FROM invites WHERE id = ?").get(id) as InviteRow | undefined;
  }

  pendingInviteBetween(fromUserId: string, phone: string): InviteRow | undefined {
    return this.sqlite
      .prepare(
        "SELECT * FROM invites WHERE from_user_id = ? AND to_phone_e164 = ? AND status = 'pending' LIMIT 1",
      )
      .get(fromUserId, phone) as InviteRow | undefined;
  }

  attachInvitesToUser(userId: string, phone: string): void {
    this.sqlite
      .prepare(
        "UPDATE invites SET to_user_id = ? WHERE to_phone_e164 = ? AND to_user_id IS NULL AND status = 'pending'",
      )
      .run(userId, phone);
  }

  listIncomingInvites(userId: string, phone: string | null): InviteRow[] {
    if (phone) {
      return this.sqlite
        .prepare(
          `SELECT * FROM invites
           WHERE status = 'pending' AND (to_user_id = ? OR (to_user_id IS NULL AND to_phone_e164 = ?))
           ORDER BY created_at DESC`,
        )
        .all(userId, phone) as InviteRow[];
    }
    return this.sqlite
      .prepare("SELECT * FROM invites WHERE status = 'pending' AND to_user_id = ? ORDER BY created_at DESC")
      .all(userId) as InviteRow[];
  }

  listOutgoingInvites(userId: string): InviteRow[] {
    return this.sqlite
      .prepare("SELECT * FROM invites WHERE status = 'pending' AND from_user_id = ? ORDER BY created_at DESC")
      .all(userId) as InviteRow[];
  }

  setInviteStatus(id: string, status: InviteRow["status"], toUserId?: string): void {
    if (toUserId) {
      this.sqlite.prepare("UPDATE invites SET status = ?, to_user_id = ? WHERE id = ?").run(status, toUserId, id);
    } else {
      this.sqlite.prepare("UPDATE invites SET status = ? WHERE id = ?").run(status, id);
    }
  }

  declinePendingBetween(userId: string, otherId: string): void {
    this.sqlite
      .prepare(
        `UPDATE invites SET status = 'declined'
         WHERE status = 'pending' AND (
           (from_user_id = ? AND to_user_id = ?) OR (from_user_id = ? AND to_user_id = ?)
         )`,
      )
      .run(userId, otherId, otherId, userId);
  }

  areFriends(a: string, b: string): boolean {
    const [userA, userB] = orderedPair(a, b);
    const row = this.sqlite
      .prepare("SELECT 1 AS ok FROM friendships WHERE user_a = ? AND user_b = ?")
      .get(userA, userB) as { ok: number } | undefined;
    return Boolean(row);
  }

  addFriendship(a: string, b: string, createdAt: number): void {
    const [userA, userB] = orderedPair(a, b);
    this.sqlite
      .prepare("INSERT OR IGNORE INTO friendships (user_a, user_b, created_at) VALUES (?, ?, ?)")
      .run(userA, userB, createdAt);
  }

  removeFriendship(a: string, b: string): void {
    const [userA, userB] = orderedPair(a, b);
    this.sqlite.prepare("DELETE FROM friendships WHERE user_a = ? AND user_b = ?").run(userA, userB);
  }

  listFriendIds(userId: string): string[] {
    if (this.closed) return [];
    const rows = this.sqlite
      .prepare("SELECT user_a, user_b FROM friendships WHERE user_a = ? OR user_b = ?")
      .all(userId, userId) as { user_a: string; user_b: string }[];
    return rows.map((row) => (row.user_a === userId ? row.user_b : row.user_a));
  }

  isBlocked(userId: string, otherId: string | null, phone: string | null): boolean {
    if (otherId) {
      const row = this.sqlite
        .prepare("SELECT 1 AS ok FROM blocks WHERE user_id = ? AND blocked_user_id = ?")
        .get(userId, otherId) as { ok: number } | undefined;
      if (row) return true;
    }
    if (phone) {
      const row = this.sqlite
        .prepare("SELECT 1 AS ok FROM blocks WHERE user_id = ? AND blocked_phone_e164 = ?")
        .get(userId, phone) as { ok: number } | undefined;
      if (row) return true;
    }
    return false;
  }

  eitherBlocked(a: UserRow, b: UserRow): boolean {
    return (
      this.isBlocked(a.id, b.id, b.phone_e164) ||
      this.isBlocked(b.id, a.id, a.phone_e164)
    );
  }

  addBlock(userId: string, blockedUserId: string | null, phone: string, createdAt: number): void {
    this.sqlite
      .prepare(
        "INSERT OR REPLACE INTO blocks (user_id, blocked_user_id, blocked_phone_e164, created_at) VALUES (?, ?, ?, ?)",
      )
      .run(userId, blockedUserId, phone, createdAt);
  }

  removeBlock(userId: string, blockedUserId: string): void {
    this.sqlite.prepare("DELETE FROM blocks WHERE user_id = ? AND blocked_user_id = ?").run(userId, blockedUserId);
  }

  listBlocks(userId: string): { blocked_user_id: string | null; blocked_phone_e164: string; created_at: number }[] {
    return this.sqlite
      .prepare("SELECT blocked_user_id, blocked_phone_e164, created_at FROM blocks WHERE user_id = ? ORDER BY created_at DESC")
      .all(userId) as { blocked_user_id: string | null; blocked_phone_e164: string; created_at: number }[];
  }

  upsertDevice(userId: string, token: string, updatedAt: number, platform: DevicePlatform = "watchos"): void {
    this.sqlite
      .prepare(
        `INSERT INTO devices (user_id, apns_token, platform, updated_at) VALUES (?, ?, ?, ?)
         ON CONFLICT(user_id, apns_token) DO UPDATE SET platform = excluded.platform, updated_at = excluded.updated_at`,
      )
      .run(userId, token, platform, updatedAt);
  }

  listDeviceTokens(userId: string): string[] {
    return this.listDevices(userId).map((row) => row.apns_token);
  }

  listDevices(userId: string): DeviceRow[] {
    return this.sqlite
      .prepare("SELECT user_id, apns_token, platform, updated_at FROM devices WHERE user_id = ?")
      .all(userId) as DeviceRow[];
  }

  insertClip(clip: ClipRow): void {
    this.sqlite
      .prepare(
        `INSERT INTO voice_clips
         (id, from_user_id, to_user_id, mime, duration_ms, path, created_at, expires_at, played_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      )
      .run(
        clip.id,
        clip.from_user_id,
        clip.to_user_id,
        clip.mime,
        clip.duration_ms,
        clip.path,
        clip.created_at,
        clip.expires_at,
        clip.played_at,
      );
  }

  getClip(id: string): ClipRow | undefined {
    return this.sqlite.prepare("SELECT * FROM voice_clips WHERE id = ?").get(id) as ClipRow | undefined;
  }

  listInbox(userId: string, now: number): ClipRow[] {
    return this.sqlite
      .prepare(
        "SELECT * FROM voice_clips WHERE to_user_id = ? AND expires_at > ? AND played_at IS NULL ORDER BY created_at DESC",
      )
      .all(userId, now) as ClipRow[];
  }

  markClipPlayed(id: string, playedAt: number): void {
    this.sqlite.prepare("UPDATE voice_clips SET played_at = ? WHERE id = ?").run(playedAt, id);
  }

  expiredClips(now: number): ClipRow[] {
    return this.sqlite.prepare("SELECT * FROM voice_clips WHERE expires_at <= ?").all(now) as ClipRow[];
  }

  deleteClip(id: string): void {
    this.sqlite.prepare("DELETE FROM voice_clips WHERE id = ?").run(id);
  }
}

export function orderedPair(a: string, b: string): [string, string] {
  return a < b ? [a, b] : [b, a];
}
