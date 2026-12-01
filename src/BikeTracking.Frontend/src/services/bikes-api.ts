import type { ApiResult, ErrorResponse } from "./users-api";
import { getApiBaseUrl } from "./api-config";

const SESSION_KEY = "bike_tracking_auth_session";

export interface Bike {
  bikeId: number;
  name: string;
  bikeCode: string;
  serialNumber?: string | null;
  hasPicture: boolean;
  startingMiles: number;
  rideMiles: number;
  totalMiles: number;
  rideCount: number;
  isRetired: boolean;
  version: number;
}

export interface BikesResponse {
  bikes: Bike[];
  lastUsedBikeId?: number | null;
}

export interface UpsertBikeRequest {
  name: string;
  bikeCode: string;
  serialNumber?: string | null;
  startingMiles: number;
  isRetired?: boolean;
  assignPastRides?: boolean;
}

export interface CreateBikeResponse {
  bike: Bike;
  assignedRideCount: number;
}

export interface MilesByBikeItem {
  bikeId: number | null;
  bikeCode: string;
  name: string;
  miles: number;
}

function getUserId(): string | null {
  try {
    const raw = sessionStorage.getItem(SESSION_KEY);
    if (!raw) {
      return null;
    }
    const parsed = JSON.parse(raw) as { userId?: number };
    return typeof parsed.userId === "number" && parsed.userId > 0
      ? parsed.userId.toString()
      : null;
  } catch {
    return null; // Malformed session payloads continue unauthenticated.
  }
}

function headers(json: boolean): Record<string, string> {
  const result: Record<string, string> = {};
  if (json) {
    result["Content-Type"] = "application/json";
  }
  const userId = getUserId();
  if (userId) {
    result["X-User-Id"] = userId;
  }
  return result;
}

async function toResult<T>(response: Response): Promise<ApiResult<T, ErrorResponse>> {
  if (response.ok) {
    const hasBody = response.status !== 204;
    return {
      ok: true,
      status: response.status,
      data: hasBody ? ((await response.json()) as T) : undefined,
    };
  }

  let error: ErrorResponse | undefined;
  try {
    error = (await response.json()) as ErrorResponse;
  } catch {
    error = undefined; // Response was not JSON.
  }
  return { ok: false, status: response.status, error };
}

async function send<T>(
  method: string,
  path: string,
  body?: unknown,
): Promise<ApiResult<T, ErrorResponse>> {
  const response = await fetch(`${getApiBaseUrl()}${path}`, {
    method,
    headers: headers(body !== undefined),
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return toResult<T>(response);
}

export function getBikes(includeRetired = false) {
  return send<BikesResponse>("GET", `/api/bikes?includeRetired=${includeRetired}`);
}

export function getBike(bikeId: number) {
  return send<Bike>("GET", `/api/bikes/${bikeId}`);
}

export function createBike(request: UpsertBikeRequest) {
  return send<CreateBikeResponse>("POST", "/api/bikes", request);
}

export function updateBike(bikeId: number, request: UpsertBikeRequest) {
  return send<Bike>("PUT", `/api/bikes/${bikeId}`, request);
}

export function deleteBike(bikeId: number) {
  return send<void>("DELETE", `/api/bikes/${bikeId}`);
}

export async function uploadBikePicture(
  bikeId: number,
  picture: Blob,
  fileName: string,
): Promise<ApiResult<void, ErrorResponse>> {
  const form = new FormData();
  form.append("picture", picture, fileName);
  const response = await fetch(`${getApiBaseUrl()}/api/bikes/${bikeId}/picture`, {
    method: "PUT",
    headers: headers(false), // browser sets the multipart boundary
    body: form,
  });
  return toResult<void>(response);
}

export function deleteBikePicture(bikeId: number) {
  return send<void>("DELETE", `/api/bikes/${bikeId}/picture`);
}

/** Image URL usable in <img src>; the userId query stands in for the header, version busts the cache. */
export function getBikePictureUrl(bikeId: number, version: number): string {
  const userId = getUserId();
  const query = `v=${version}${userId ? `&userId=${encodeURIComponent(userId)}` : ""}`;
  return `${getApiBaseUrl()}/api/bikes/${bikeId}/picture?${query}`;
}
