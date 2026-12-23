import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import {
  authHeaders,
  parseError,
  parseUserId,
  refreshingAuthHeaders,
} from "./auth-session";

const SESSION_KEY = "bike_tracking_auth_session";
const stored = JSON.stringify({ userId: 7, userName: "rider" });

beforeEach(() => sessionStorage.clear());
afterEach(() => vi.useRealTimers());

describe("parseUserId", () => {
  it.each([
    null,
    "not json",
    "null",
    "{}",
    '{"userId":"7"}',
    '{"userId":0}',
    '{"userId":-1}',
  ])("returns undefined for %s", (raw) => {
    expect(parseUserId(raw)).toBeUndefined();
  });

  it("returns a valid user id", () => {
    expect(parseUserId(stored)).toBe(7);
  });
});

describe("authHeaders", () => {
  it("is empty without a session", () => {
    expect(authHeaders({ json: false })).toEqual({});
  });

  it("adds Content-Type only for json", () => {
    expect(authHeaders({ json: true })).toEqual({
      "Content-Type": "application/json",
    });
  });

  it("adds X-User-Id and leaves the session untouched", () => {
    sessionStorage.setItem(SESSION_KEY, stored);

    expect(authHeaders({ json: false })).toEqual({ "X-User-Id": "7" });
    expect(sessionStorage.getItem(SESSION_KEY)).toBe(stored);
  });
});

describe("refreshingAuthHeaders", () => {
  it("adds X-User-Id and extends the session by 7 days", () => {
    vi.useFakeTimers({ now: new Date("2026-01-01T00:00:00.000Z") });
    sessionStorage.setItem(SESSION_KEY, stored);

    expect(refreshingAuthHeaders({ json: false })).toEqual({
      "X-User-Id": "7",
    });
    expect(JSON.parse(sessionStorage.getItem(SESSION_KEY)!)).toEqual({
      userId: 7,
      userName: "rider",
      lastActivityAtUtc: "2026-01-01T00:00:00.000Z",
      expiresAtUtc: "2026-01-08T00:00:00.000Z",
    });
  });

  it("does not write a session without a valid user id", () => {
    sessionStorage.setItem(SESSION_KEY, "{}");

    expect(refreshingAuthHeaders({ json: false })).toEqual({});
    expect(sessionStorage.getItem(SESSION_KEY)).toBe("{}");
  });
});

describe("parseError", () => {
  it("returns the JSON body", async () => {
    const body = { code: "bad", message: "Bad input" };

    await expect(
      parseError(new Response(JSON.stringify(body), { status: 400 })),
    ).resolves.toEqual(body);
  });

  it("returns undefined for a non-JSON body", async () => {
    await expect(
      parseError(new Response("oops", { status: 500 })),
    ).resolves.toBeUndefined();
  });
});
