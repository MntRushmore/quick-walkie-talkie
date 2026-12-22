const ALLOWED_CLIP_MIMES = new Set([
  "audio/mp4",
  "audio/m4a",
  "audio/x-m4a",
  "audio/aac",
  "audio/mp4a-latm",
  "audio/mpeg",
  "audio/3gpp",
  "audio/3gpp2",
]);

export function normalizeClipMime(mime: string | undefined, bytes?: Buffer): string {
  const raw = (mime ?? "audio/mp4").toLowerCase().split(";")[0]?.trim() || "audio/mp4";
  if (
    raw === "audio/m4a" ||
    raw === "audio/x-m4a" ||
    raw === "audio/aac" ||
    raw === "audio/mp4a-latm" ||
    raw === "audio/mpeg"
  ) {
    return "audio/mp4";
  }
  if (ALLOWED_CLIP_MIMES.has(raw)) return raw === "audio/mp4" ? "audio/mp4" : raw;
  if (bytes && looksLikeMp4(bytes)) return "audio/mp4";
  return "audio/mp4";
}

export function isSupportedClipMime(mime: string | undefined): boolean {
  if (!mime) return true;
  const raw = mime.toLowerCase().split(";")[0]?.trim() ?? "";
  return !raw || ALLOWED_CLIP_MIMES.has(raw);
}

export function looksLikeMp4(bytes: Buffer): boolean {
  return bytes.length >= 12 && bytes.subarray(4, 8).toString("ascii") === "ftyp";
}

export function playbackContentType(mime: string): string {
  const normalized = normalizeClipMime(mime);
  if (normalized === "audio/3gpp" || normalized === "audio/3gpp2") return normalized;
  return "audio/mp4";
}
