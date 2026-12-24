import type { IncomingMessage } from "node:http";
import type { WebSocket } from "ws";
import { WebSocketServer } from "ws";
import type { AppConfig } from "./config.js";
import type { WalkieDb } from "./db.js";
import { verifySession } from "./tokens.js";

export type RelayHub = {
  isOnline: (userId: string) => boolean;
  send: (userId: string, payload: unknown) => void;
  broadcastPresence: (userId: string, online: boolean) => void;
  close: () => void;
};

type Client = {
  userId: string;
  socket: WebSocket;
};

const MAX_AUDIO_CHARS = 2_000_000;

export function attachRealtime(
  server: import("node:http").Server,
  config: AppConfig,
  db: WalkieDb,
  onTalkEnd: (
    fromUserId: string,
    toUserId: string,
    audioBase64: string | null,
    mime: string,
    durationMs: number,
    clientNonce?: string,
  ) => Promise<string | null>,
): RelayHub {
  const wss = new WebSocketServer({ server, path: "/ws", maxPayload: 2_500_000 });
  const clients = new Map<string, Set<Client>>();

  function socketsFor(userId: string): Set<Client> {
    let set = clients.get(userId);
    if (!set) {
      set = new Set();
      clients.set(userId, set);
    }
    return set;
  }

  function isOnline(userId: string): boolean {
    return (clients.get(userId)?.size ?? 0) > 0;
  }

  function send(userId: string, payload: unknown): void {
    const encoded = JSON.stringify(payload);
    for (const client of clients.get(userId) ?? []) {
      if (client.socket.readyState === client.socket.OPEN) {
        client.socket.send(encoded);
      }
    }
  }

  async function broadcastPresence(userId: string, online: boolean): Promise<void> {
    if (db.isClosed) return;
    for (const friendId of await db.listFriendIds(userId)) {
      send(friendId, { type: "presence", userId, online });
    }
  }

  wss.on("connection", (socket, req: IncomingMessage) => {
    void handleConnection(socket, req);
  });

  async function handleConnection(socket: WebSocket, req: IncomingMessage): Promise<void> {
    const url = new URL(req.url ?? "/ws", "http://localhost");
    const token = url.searchParams.get("token") ?? "";
    const session = token ? await verifySession(config, db, token) : null;
    if (!session) {
      socket.close(4401, "unauthorized");
      return;
    }

    const client: Client = { userId: session.userId, socket };
    const wasOnline = isOnline(session.userId);
    socketsFor(session.userId).add(client);
    socket.send(JSON.stringify({ type: "welcome", userId: session.userId }));
    if (!wasOnline) void broadcastPresence(session.userId, true).catch(() => undefined);

    socket.on("message", (raw) => {
      void handleMessage(client, raw.toString());
    });

    socket.on("close", () => {
      const set = clients.get(session.userId);
      set?.delete(client);
      if (set && set.size === 0) {
        clients.delete(session.userId);
        void broadcastPresence(session.userId, false).catch(() => undefined);
      }
    });
  }

  async function handleMessage(client: Client, raw: string): Promise<void> {
    let message: Record<string, unknown>;
    try {
      message = JSON.parse(raw) as Record<string, unknown>;
    } catch {
      client.socket.send(JSON.stringify({ type: "error", message: "Invalid JSON" }));
      return;
    }

    const type = String(message.type ?? "");
    if (type === "ping") {
      client.socket.send(JSON.stringify({ type: "pong" }));
      return;
    }

    const toUserId = typeof message.toUserId === "string" ? message.toUserId : "";
    if (!toUserId) {
      client.socket.send(JSON.stringify({ type: "error", message: "toUserId is required" }));
      return;
    }

    const from = await db.getUser(client.userId);
    const to = await db.getUser(toUserId);
    if (!from || !to || !await db.areFriends(from.id, to.id) || await db.eitherBlocked(from, to)) {
      client.socket.send(JSON.stringify({ type: "error", message: "Walkie-talkie is only available after both people accept." }));
      return;
    }

    if (type === "talk_start") {
      send(toUserId, {
        type: "incoming_start",
        fromUserId: from.id,
        fromName: from.display_name,
      });
      return;
    }

    if (type === "talk_chunk") {
      const data = typeof message.data === "string" ? message.data : "";
      if (!data || data.length > MAX_AUDIO_CHARS) {
        client.socket.send(JSON.stringify({ type: "error", message: "Audio chunk is missing or too large" }));
        return;
      }
      send(toUserId, {
        type: "incoming_chunk",
        fromUserId: from.id,
        seq: Number(message.seq ?? 0),
        mime: typeof message.mime === "string" ? message.mime : "audio/mp4",
        data,
      });
      return;
    }

    if (type === "talk_end") {
      const audio = typeof message.audio === "string" ? message.audio : null;
      const mime = typeof message.mime === "string" ? message.mime : "audio/mp4";
      const durationMs = Math.max(0, Math.min(20_000, Number(message.durationMs ?? 0)));
      const clientNonce = typeof message.clientNonce === "string" ? message.clientNonce : "";
      if (audio && audio.length > MAX_AUDIO_CHARS) {
        client.socket.send(JSON.stringify({ type: "error", message: "Audio clip is too large" }));
        return;
      }
      const clipId = await onTalkEnd(from.id, to.id, audio, mime, durationMs, clientNonce);
      send(toUserId, {
        type: "incoming_end",
        fromUserId: from.id,
        fromName: from.display_name,
        clipId,
        durationMs,
        mime,
        audio,
        live: isOnline(toUserId),
      });
      return;
    }

    client.socket.send(JSON.stringify({ type: "error", message: "Unknown message type" }));
  }

  return {
    isOnline,
    send,
    broadcastPresence,
    close: () => {
      for (const socket of wss.clients) socket.terminate();
      wss.close();
    },
  };
}
