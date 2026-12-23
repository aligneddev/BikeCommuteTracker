import type { ErrorResponse } from "./users-api";

const SESSION_KEY = "bike_tracking_auth_session";
const SESSION_WINDOW_MS = 7 * 24 * 60 * 60 * 1000;

export function parseUserId(raw: string | null): number | undefined {
  if (!raw) {
    return undefined;
  }
  try {
    const userId = (JSON.parse(raw) as { userId?: unknown } | null)?.userId;
    return typeof userId === "number" && userId > 0 ? userId : undefined;
  } catch {
    return undefined; // Malformed session payloads continue unauthenticated.
  }
}

export function getUserId(): number | undefined {
  return parseUserId(sessionStorage.getItem(SESSION_KEY));
}

function toHeaders(
  userId: number | undefined,
  json: boolean,
): Record<string, string> {
  return {
    ...(json ? { "Content-Type": "application/json" } : {}),
    ...(userId ? { "X-User-Id": userId.toString() } : {}),
  };
}

export function authHeaders({ json }: { json: boolean }): Record<string, string> {
  return toHeaders(getUserId(), json);
}

/** Like authHeaders, but also extends the session expiry. */
export function refreshingAuthHeaders({
  json,
}: {
  json: boolean;
}): Record<string, string> {
  const raw = sessionStorage.getItem(SESSION_KEY);
  const userId = parseUserId(raw);
  if (raw && userId) {
    const now = Date.now();
    sessionStorage.setItem(
      SESSION_KEY,
      JSON.stringify({
        ...(JSON.parse(raw) as object),
        lastActivityAtUtc: new Date(now).toISOString(),
        expiresAtUtc: new Date(now + SESSION_WINDOW_MS).toISOString(),
      }),
    );
  }
  return toHeaders(userId, json);
}

export async function parseError<TError = ErrorResponse>(
  response: Response,
): Promise<TError | undefined> {
  try {
    return (await response.json()) as TError;
  } catch {
    return undefined; // Response was not JSON.
  }
}
