import { getApiBaseUrl } from "./api-config";
export type CompassDirection =
  | "North"
  | "NE"
  | "NW"
  | "South"
  | "SE"
  | "SW"
  | "East"
  | "West";

export const COMPASS_DIRECTIONS: CompassDirection[] = [
  "North",
  "NE",
  "East",
  "SE",
  "South",
  "SW",
  "West",
  "NW",
];

export interface RecordRideRequest {
  rideDateTimeLocal: string;
  miles: number;
  rideMinutes?: number;
  temperature?: number;
  gasPricePerGallon?: number;
  windSpeedMph?: number;
  windDirectionDeg?: number;
  relativeHumidityPercent?: number;
  cloudCoverPercent?: number;
  precipitationType?: string;
  note?: string;
  weatherUserOverridden?: boolean;
  difficulty?: number;
  primaryTravelDirection?: CompassDirection;
  selectedPresetId?: number;
  bikeId?: number | null;
}

export interface RecordRideSuccessResponse {
  rideId: number;
  riderId: number;
  savedAtUtc: string;
  eventStatus: string;
}

export interface GasPriceResponse {
  date: string;
  pricePerGallon: number | null;
  isAvailable: boolean;
  dataSource: string | null;
  grade: "Regular" | "Premium";
}

export interface RideWeatherResponse {
  rideDateTimeLocal: string;
  temperature?: number;
  windSpeedMph?: number;
  windDirectionDeg?: number;
  relativeHumidityPercent?: number;
  cloudCoverPercent?: number;
  precipitationType?: string;
  isAvailable: boolean;
}

export type RidePresetPeriodTag = "morning" | "afternoon";

export const PERIOD_TAG_DEFAULT_DIRECTIONS: Record<
  RidePresetPeriodTag,
  CompassDirection
> = {
  morning: "SW",
  afternoon: "NE",
};

export interface RidePreset {
  presetId: number;
  name: string;
  primaryDirection: CompassDirection;
  periodTag: RidePresetPeriodTag;
  exactStartTimeLocal: string;
  durationMinutes: number;
  miles: number;
  lastUsedAtUtc: string | null;
  updatedAtUtc: string;
  bikeId?: number | null;
}

export interface RidePresetsResponse {
  presets: RidePreset[];
  generatedAtUtc: string;
}

export interface UpsertRidePresetRequest {
  name: string;
  primaryDirection: CompassDirection;
  periodTag: RidePresetPeriodTag;
  exactStartTimeLocal: string;
  durationMinutes: number;
  miles: number;
  bikeId?: number | null;
}

export interface DeleteRidePresetResponse {
  presetId: number;
  deletedAtUtc: string;
  message: string;
}

export interface EditRideRequest {
  rideDateTimeLocal: string;
  miles: number;
  rideMinutes?: number;
  temperature?: number;
  gasPricePerGallon?: number;
  windSpeedMph?: number;
  windDirectionDeg?: number;
  relativeHumidityPercent?: number;
  cloudCoverPercent?: number;
  precipitationType?: string;
  note?: string;
  weatherUserOverridden?: boolean;
  difficulty?: number;
  primaryTravelDirection?: CompassDirection;
  /** Always sent on edit: null clears the ride's bike. */
  bikeId?: number | null;
  expectedVersion: number;
}

export interface EditRideResponse {
  rideId: number;
  newVersion: number;
  message: string;
}

export interface EditRideConflictResponse {
  code: "RIDE_VERSION_CONFLICT";
  message: string;
  currentVersion: number;
}

export interface EditRideErrorResult {
  code: string;
  message: string;
  currentVersion?: number;
}

export interface DeleteRideSuccessResponse {
  rideId: number;
  deletedAt: string;
  message: string;
  isIdempotent?: boolean;
}

export interface DeleteRideErrorResult {
  code: string;
  message: string;
}

export type DeleteRideResult =
  | { ok: true; value: DeleteRideSuccessResponse }
  | { ok: false; error: DeleteRideErrorResult };

export type EditRideResult =
  | { ok: true; value: EditRideResponse }
  | { ok: false; error: EditRideErrorResult };

/**
 * Aggregated miles and ride count for a defined period (thisMonth, thisYear, allTime, or filtered).
 */
export interface MileageSummary {
  miles: number;
  rideCount: number;
  period: "thisMonth" | "thisYear" | "allTime" | "filtered";
}

/**
 * A single ride row for display in the history grid.
 */
export interface RideHistoryRow {
  rideId: number;
  rideDateTimeLocal: string;
  miles: number;
  rideMinutes?: number;
  temperature?: number;
  gasPricePerGallon?: number;
  windSpeedMph?: number;
  windDirectionDeg?: number;
  relativeHumidityPercent?: number;
  cloudCoverPercent?: number;
  precipitationType?: string;
  note?: string;
  weatherUserOverridden?: boolean;
  difficulty?: number;
  primaryTravelDirection?: CompassDirection;
  windResistanceRating?: number;
  importSource?: string;
  bikeId?: number | null;
  bikeCode?: string | null;
}

/**
 * Nested container for summary totals by period.
 */
export interface RideHistorySummaries {
  thisMonth: MileageSummary;
  thisYear: MileageSummary;
  allTime: MileageSummary;
}

/**
 * Full response for GET /api/rides/history endpoint: summaries + filtered total + paged rows.
 */
export interface RideHistoryResponse {
  summaries: RideHistorySummaries;
  filteredTotal: MileageSummary;
  rides: RideHistoryRow[];
  page: number;
  pageSize: number;
  totalRows: number;
}

const SESSION_KEY = "bike_tracking_auth_session";
const SESSION_WINDOW_MS = 7 * 24 * 60 * 60 * 1000;

function nowIso(): string {
  return new Date().toISOString();
}

function computeExpiryFromActivity(lastActivityUtcIso: string): string {
  return new Date(
    new Date(lastActivityUtcIso).getTime() + SESSION_WINDOW_MS,
  ).toISOString();
}

function getAuthHeaders(): Record<string, string> {
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
  };

  try {
    const raw = sessionStorage.getItem(SESSION_KEY);
    if (!raw) {
      return headers;
    }

    const parsed = JSON.parse(raw) as {
      userId?: number;
      userName?: string;
      lastActivityAtUtc?: string;
      expiresAtUtc?: string;
    };
    if (typeof parsed.userId === "number" && parsed.userId > 0) {
      const lastActivityAtUtc = nowIso();
      sessionStorage.setItem(
        SESSION_KEY,
        JSON.stringify({
          ...parsed,
          lastActivityAtUtc,
          expiresAtUtc: computeExpiryFromActivity(lastActivityAtUtc),
        }),
      );
      headers["X-User-Id"] = parsed.userId.toString();
    }
  } catch {
    // Ignore malformed session payloads and continue unauthenticated.
  }

  return headers;
}

async function parseErrorMessage(
  response: Response,
  fallback: string,
): Promise<string> {
  try {
    const payload = (await response.json()) as { message?: string };
    if (payload.message && payload.message.length > 0) {
      return payload.message;
    }
  } catch {
    // Response was not JSON.
  }

  return fallback;
}

export async function recordRide(
  request: RecordRideRequest,
): Promise<RecordRideSuccessResponse> {
  const response = await fetch(`${getApiBaseUrl()}/api/rides`, {
    method: "POST",
    headers: getAuthHeaders(),
    body: JSON.stringify(request),
  });

  if (!response.ok) {
    throw new Error(await parseErrorMessage(response, "Failed to record ride"));
  }

  return response.json();
}

export async function getGasPrice(
  date: string,
  grade?: "Regular" | "Premium",
): Promise<GasPriceResponse> {
  const params = new URLSearchParams({ date });
  if (grade) {
    params.set("grade", grade);
  }

  const response = await fetch(`${getApiBaseUrl()}/api/rides/gas-price?${params.toString()}`, {
    method: "GET",
    headers: getAuthHeaders(),
  });

  if (!response.ok) {
    throw new Error(
      await parseErrorMessage(response, "Failed to fetch gas price"),
    );
  }

  return response.json();
}

export async function getRideWeather(
  rideDateTimeLocal: string,
): Promise<RideWeatherResponse> {
  const response = await fetch(
    `${getApiBaseUrl()}/api/rides/weather?rideDateTimeLocal=${encodeURIComponent(rideDateTimeLocal)}`,
    {
      method: "GET",
      headers: getAuthHeaders(),
    },
  );

  if (!response.ok) {
    throw new Error(
      await parseErrorMessage(response, "Failed to fetch ride weather"),
    );
  }

  return response.json();
}

export async function getRidePresets(): Promise<RidePresetsResponse> {
  const response = await fetch(`${getApiBaseUrl()}/api/rides/presets`, {
    method: "GET",
    headers: getAuthHeaders(),
  });

  if (!response.ok) {
    throw new Error(
      await parseErrorMessage(response, "Failed to fetch ride presets"),
    );
  }

  return response.json();
}

export async function createRidePreset(
  request: UpsertRidePresetRequest,
): Promise<RidePreset> {
  const response = await fetch(`${getApiBaseUrl()}/api/rides/presets`, {
    method: "POST",
    headers: getAuthHeaders(),
    body: JSON.stringify(request),
  });

  if (!response.ok) {
    throw new Error(
      await parseErrorMessage(response, "Failed to create ride preset"),
    );
  }

  return response.json();
}

export async function updateRidePreset(
  presetId: number,
  request: UpsertRidePresetRequest,
): Promise<RidePreset> {
  const response = await fetch(
    `${getApiBaseUrl()}/api/rides/presets/${presetId}`,
    {
      method: "PUT",
      headers: getAuthHeaders(),
      body: JSON.stringify(request),
    },
  );

  if (!response.ok) {
    throw new Error(
      await parseErrorMessage(response, "Failed to update ride preset"),
    );
  }

  return response.json();
}

export async function deleteRidePreset(
  presetId: number,
): Promise<DeleteRidePresetResponse> {
  const response = await fetch(
    `${getApiBaseUrl()}/api/rides/presets/${presetId}`,
    {
      method: "DELETE",
      headers: getAuthHeaders(),
    },
  );

  if (!response.ok) {
    throw new Error(
      await parseErrorMessage(response, "Failed to delete ride preset"),
    );
  }

  return response.json();
}

export async function editRide(
  rideId: number,
  request: EditRideRequest,
): Promise<EditRideResult> {
  const response = await fetch(`${getApiBaseUrl()}/api/rides/${rideId}`, {
    method: "PUT",
    headers: getAuthHeaders(),
    body: JSON.stringify(request),
  });

  if (response.ok) {
    return { ok: true, value: (await response.json()) as EditRideResponse };
  }

  try {
    if (response.status === 409) {
      const payload = (await response.json()) as EditRideConflictResponse;
      return {
        ok: false,
        error: {
          code: payload.code,
          message: payload.message,
          currentVersion: payload.currentVersion,
        },
      };
    }

    const payload = (await response.json()) as {
      code?: string;
      message?: string;
      currentVersion?: number;
    };

    return {
      ok: false,
      error: {
        code: payload.code ?? `HTTP_${response.status}`,
        message: payload.message ?? "Failed to edit ride",
        currentVersion: payload.currentVersion,
      },
    };
  } catch {
    return {
      ok: false,
      error: {
        code: `HTTP_${response.status}`,
        message: "Failed to edit ride",
      },
    };
  }
}

export async function deleteRide(rideId: number): Promise<DeleteRideResult> {
  const response = await fetch(`${getApiBaseUrl()}/api/rides/${rideId}`, {
    method: "DELETE",
    headers: getAuthHeaders(),
  });

  if (response.ok) {
    return {
      ok: true,
      value: (await response.json()) as DeleteRideSuccessResponse,
    };
  }

  try {
    const payload = (await response.json()) as {
      code?: string;
      error?: string;
      message?: string;
    };

    return {
      ok: false,
      error: {
        code: payload.code ?? payload.error ?? `HTTP_${response.status}`,
        message: payload.message ?? "Failed to delete ride",
      },
    };
  } catch {
    return {
      ok: false,
      error: {
        code: `HTTP_${response.status}`,
        message: "Failed to delete ride",
      },
    };
  }
}

/**
 * Query parameters for ride history filtering and pagination.
 */
export interface GetRideHistoryParams {
  from?: string; // ISO date string (YYYY-MM-DD)
  to?: string; // ISO date string (YYYY-MM-DD)
  page?: number;
  pageSize?: number;
}

/**
 * Serialize query parameters for ride history fetch.
 */
function serializeRideHistoryParams(params: GetRideHistoryParams): string {
  const searchParams = new URLSearchParams();

  if (params.from) {
    searchParams.set("from", params.from);
  }
  if (params.to) {
    searchParams.set("to", params.to);
  }
  if (params.page !== undefined && params.page > 0) {
    searchParams.set("page", params.page.toString());
  }
  if (params.pageSize !== undefined && params.pageSize > 0) {
    searchParams.set("pageSize", params.pageSize.toString());
  }

  return searchParams.toString();
}

/**
 * Fetch ride history with optional date range filtering and pagination.
 * @param params Query parameters for filtering and pagination
 * @returns Ride history response with summaries, filtered rides, and pagination info
 */
export async function getRideHistory(
  params: GetRideHistoryParams = {},
): Promise<RideHistoryResponse> {
  const queryString = serializeRideHistoryParams(params);
  const url = queryString
    ? `${getApiBaseUrl()}/api/rides/history?${queryString}`
    : `${getApiBaseUrl()}/api/rides/history`;

  const response = await fetch(url, {
    method: "GET",
    headers: getAuthHeaders(),
  });

  if (!response.ok) {
    const errorMsg = await parseErrorMessage(
      response,
      "Failed to fetch ride history",
    );
    // Provide specific error message for invalid date range
    if (response.status === 400 && errorMsg.includes("date range")) {
      throw new Error(errorMsg);
    }
    throw new Error(errorMsg);
  }

  return response.json() as Promise<RideHistoryResponse>;
}
