import { type ApiResult } from "./users-api";
import { getApiBaseUrl } from "./api-config";
import { authHeaders, parseError } from "./auth-session";

export interface ImportPreviewRequest {
  fileName: string;
  contentBase64: string;
}

export interface ImportValidationError {
  rowNumber: number;
  code: string;
  message: string;
  field?: string | null;
}

export interface ImportDuplicateMatch {
  existingRideId: number;
  existingRideDate: string;
  existingMiles: number;
}

export interface ImportPreviewRow {
  rowNumber: number;
  date?: string | null;
  miles?: number | null;
  rideMinutes?: number | null;
  temperature?: number | null;
  tags?: string | null;
  notes?: string | null;
  isValid: boolean;
  errors: ImportValidationError[];
  duplicateMatches: ImportDuplicateMatch[];
  bikeCode?: string | null;
}

export interface ImportPreviewResponse {
  importJobId: number;
  totalRows: number;
  validRows: number;
  invalidRows: number;
  duplicateRows: number;
  requiresDuplicateResolution: boolean;
  rows: ImportPreviewRow[];
}

export interface ImportDuplicateResolution {
  rowNumber: number;
  action: "keep-existing" | "replace-with-import";
}

export interface ImportStartRequest {
  importJobId: number;
  overrideAllDuplicates: boolean;
  resolutions?: ImportDuplicateResolution[] | null;
}

export interface ImportStartResponse {
  importJobId: number;
  status: string;
  startedAtUtc: string;
}

export interface ImportStatusResponse {
  importJobId: number;
  status: string;
  totalRows: number;
  processedRows: number;
  importedRows: number;
  skippedRows: number;
  failedRows: number;
  percentComplete?: number | null;
  etaMinutesRounded?: number | null;
  createdAtUtc: string;
  startedAtUtc?: string | null;
  completedAtUtc?: string | null;
  lastError?: string | null;
}

export interface ImportCancelResponse {
  importJobId: number;
  status: string;
  processedRows: number;
  importedRows: number;
  skippedRows: number;
  failedRows: number;
  cancelledAtUtc: string;
}

async function postJson<TSuccess>(
  path: string,
  payload: unknown,
): Promise<ApiResult<TSuccess>> {
  const response = await fetch(`${getApiBaseUrl()}${path}`, {
    method: "POST",
    headers: authHeaders({ json: true }),
    body: JSON.stringify(payload),
  });

  if (response.ok) {
    return {
      ok: true,
      status: response.status,
      data: (await response.json()) as TSuccess,
    };
  }

  const parsedError = await parseError(response);

  return {
    ok: false,
    status: response.status,
    error: parsedError,
  };
}

async function getJson<TSuccess>(path: string): Promise<ApiResult<TSuccess>> {
  const response = await fetch(`${getApiBaseUrl()}${path}`, {
    headers: authHeaders({ json: false }),
  });

  if (response.ok) {
    return {
      ok: true,
      status: response.status,
      data: (await response.json()) as TSuccess,
    };
  }

  const parsedError = await parseError(response);

  return {
    ok: false,
    status: response.status,
    error: parsedError,
  };
}

export function previewImportCsv(
  payload: ImportPreviewRequest,
): Promise<ApiResult<ImportPreviewResponse>> {
  return postJson<ImportPreviewResponse>("/api/imports/preview", payload);
}

export function startImportCsv(
  payload: ImportStartRequest,
): Promise<ApiResult<ImportStartResponse>> {
  return postJson<ImportStartResponse>("/api/imports/start", payload);
}

export function getImportStatus(
  importJobId: number,
): Promise<ApiResult<ImportStatusResponse>> {
  return getJson<ImportStatusResponse>(`/api/imports/${importJobId}/status`);
}

export function cancelImport(
  importJobId: number,
): Promise<ApiResult<ImportCancelResponse>> {
  return postJson<ImportCancelResponse>(
    `/api/imports/${importJobId}/cancel`,
    {},
  );
}

export async function downloadSampleCsv(): Promise<void> {
  const response = await fetch(`${getApiBaseUrl()}/api/rides/csv-sample`, {
    headers: authHeaders({ json: false }),
  });

  if (!response.ok) {
    throw new Error(`Failed to download sample CSV: ${response.status}`);
  }

  const blob = await response.blob();
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement("a");
  anchor.href = url;
  anchor.download = "ride-import-sample.csv";
  anchor.click();
  URL.revokeObjectURL(url);
}
