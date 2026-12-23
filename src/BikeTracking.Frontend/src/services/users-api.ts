import { getApiBaseUrl } from "./api-config";
import { parseError, refreshingAuthHeaders } from "./auth-session";

export interface SignupRequest {
  name: string;
  pin: string;
}

export interface SignupSuccessResponse {
  userId: number;
  userName: string;
  createdAtUtc: string;
  eventStatus: "queued" | "published";
}

export interface IdentifyRequest {
  name: string;
  pin: string;
}

export interface IdentifySuccessResponse {
  userId: number;
  userName: string;
  authorized: true;
}

export interface UserSettingsUpsertRequest {
  averageCarMpg?: number | null;
  yearlyGoalMiles?: number | null;
  oilChangePrice?: number | null;
  mileageRateCents?: number | null;
  locationLabel?: string | null;
  latitude?: number | null;
  longitude?: number | null;
  dashboardGallonsAvoidedEnabled?: boolean | null;
  dashboardGoalProgressEnabled?: boolean | null;
  weatherApiKey?: string | null;
  eiaGasApiKey?: string | null;
  gasGrade?: "Regular" | "Premium" | null;
}

export interface UserSettingsView {
  averageCarMpg: number | null;
  yearlyGoalMiles: number | null;
  oilChangePrice: number | null;
  mileageRateCents: number | null;
  locationLabel: string | null;
  latitude: number | null;
  longitude: number | null;
  dashboardGallonsAvoidedEnabled: boolean;
  dashboardGoalProgressEnabled: boolean;
  updatedAtUtc: string | null;
  weatherApiKey: string | null;
  eiaGasApiKey: string | null;
  gasGrade: "Regular" | "Premium";
}

export interface UserSettingsResponse {
  hasSettings: boolean;
  settings: UserSettingsView;
}

export interface ErrorResponse {
  code: string;
  message: string;
  details?: string[];
}

export interface ThrottleResponse {
  code: "throttled";
  message: string;
  retryAfterSeconds: number;
}

export interface ApiResult<TSuccess, TError = ErrorResponse> {
  ok: boolean;
  status: number;
  data?: TSuccess;
  error?: TError;
  retryAfterSeconds?: number;
}

async function postJson<TSuccess, TError = ErrorResponse>(
  path: string,
  payload: unknown,
): Promise<ApiResult<TSuccess, TError>> {
  const response = await fetch(`${getApiBaseUrl()}${path}`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
    },
    body: JSON.stringify(payload),
  });

  const retryAfterHeader = response.headers.get("Retry-After");
  const retryAfterSeconds = retryAfterHeader
    ? Number.parseInt(retryAfterHeader, 10)
    : undefined;

  if (response.ok) {
    const data = (await response.json()) as TSuccess;
    return {
      ok: true,
      status: response.status,
      data,
      retryAfterSeconds,
    };
  }

  const parsedError = await parseError<TError>(response);

  return {
    ok: false,
    status: response.status,
    error: parsedError,
    retryAfterSeconds,
  };
}

async function getJson<TSuccess, TError = ErrorResponse>(
  path: string,
): Promise<ApiResult<TSuccess, TError>> {
  const response = await fetch(`${getApiBaseUrl()}${path}`, {
    headers: refreshingAuthHeaders({ json: false }),
  });

  if (response.ok) {
    const data = (await response.json()) as TSuccess;
    return {
      ok: true,
      status: response.status,
      data,
    };
  }

  const parsedError = await parseError<TError>(response);

  return {
    ok: false,
    status: response.status,
    error: parsedError,
  };
}

async function putJson<TSuccess, TError = ErrorResponse>(
  path: string,
  payload: unknown,
): Promise<ApiResult<TSuccess, TError>> {
  const response = await fetch(`${getApiBaseUrl()}${path}`, {
    method: "PUT",
    headers: refreshingAuthHeaders({ json: true }),
    body: JSON.stringify(payload),
  });

  if (response.ok) {
    const data = (await response.json()) as TSuccess;
    return {
      ok: true,
      status: response.status,
      data,
    };
  }

  const parsedError = await parseError<TError>(response);

  return {
    ok: false,
    status: response.status,
    error: parsedError,
  };
}

export function signupUser(
  payload: SignupRequest,
): Promise<ApiResult<SignupSuccessResponse>> {
  return postJson<SignupSuccessResponse>("/api/users/signup", payload);
}

export function identifyUser(
  payload: IdentifyRequest,
): Promise<
  ApiResult<IdentifySuccessResponse, ErrorResponse | ThrottleResponse>
> {
  return postJson<IdentifySuccessResponse, ErrorResponse | ThrottleResponse>(
    "/api/users/identify",
    payload,
  );
}

export function loginUser(
  payload: IdentifyRequest,
): Promise<
  ApiResult<IdentifySuccessResponse, ErrorResponse | ThrottleResponse>
> {
  return postJson<IdentifySuccessResponse, ErrorResponse | ThrottleResponse>(
    "/api/users/identify",
    payload,
  );
}

export function getUserSettings(): Promise<ApiResult<UserSettingsResponse>> {
  return getJson<UserSettingsResponse>("/api/users/me/settings");
}

export function saveUserSettings(
  payload: UserSettingsUpsertRequest,
): Promise<ApiResult<UserSettingsResponse>> {
  return putJson<UserSettingsResponse>("/api/users/me/settings", payload);
}
