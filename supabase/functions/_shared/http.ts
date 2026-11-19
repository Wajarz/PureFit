// Utilitas HTTP bersama untuk Edge Functions PureFit.

export const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

/** Error dengan status HTTP dan pesan yang aman ditampilkan ke pengguna. */
export class HttpError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

export function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

export function errorResponse(error: unknown): Response {
  if (error instanceof HttpError) {
    return jsonResponse({ error: error.message }, error.status);
  }
  console.error("Unhandled error", error);
  return jsonResponse(
    { error: "Terjadi kesalahan di server. Coba lagi sebentar lagi." },
    500,
  );
}

export async function readJson(req: Request, maxBytes: number): Promise<Record<string, unknown>> {
  const length = Number(req.headers.get("content-length") ?? "0");
  if (length > maxBytes) {
    throw new HttpError(413, "Data yang dikirim terlalu besar.");
  }
  let body: unknown;
  try {
    body = await req.json();
  } catch {
    throw new HttpError(400, "Format permintaan tidak valid.");
  }
  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    throw new HttpError(400, "Format permintaan tidak valid.");
  }
  return body as Record<string, unknown>;
}

/** Hapus karakter kontrol (kecuali baris baru/tab) dan rapikan spasi. */
export function sanitizeText(value: unknown, maxLength: number): string {
  if (typeof value !== "string") return "";
  return value
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, "")
    .trim()
    .slice(0, maxLength);
}

export function clampNumber(
  value: unknown,
  min: number,
  max: number,
  fallback = 0,
): number {
  const n = typeof value === "number" ? value : Number(value);
  if (!Number.isFinite(n)) return fallback;
  return Math.min(max, Math.max(min, n));
}
