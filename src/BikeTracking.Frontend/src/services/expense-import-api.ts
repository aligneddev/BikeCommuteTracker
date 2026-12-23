import type { ApiResult, ErrorResponse } from "./users-api";
import { getApiBaseUrl } from "./api-config";
import { authHeaders, parseError } from "./auth-session";

export interface ExpenseImportPreviewResponse {
  jobId: number;
  fileName: string;
  totalRows: number;
  validRows: number;
  invalidRows: number;
  duplicateCount: number;
  errors: ExpenseImportRowError[];
  duplicates: ExpenseImportDuplicateConflict[];
  canConfirmImport: boolean;
}

export interface ExpenseImportRowError {
  rowNumber: number;
  field: string;
  message: string;
}

export interface ExistingExpenseMatch {
  expenseId: number;
  expenseDate: string;
  amount: number;
  note: string | null;
}

export interface ExpenseImportDuplicateConflict {
  rowNumber: number;
  expenseDate: string;
  amount: number;
  note: string | null;
  existingMatches: ExistingExpenseMatch[];
}

export interface ExpenseImportPreviewRequest {
  file: File;
}

export interface ConfirmExpenseImportRequest {
  overrideAllDuplicates: boolean;
  duplicateChoices: Array<{
    rowNumber: number;
    resolution: "keep-existing" | "replace-with-import";
  }>;
}

export interface ExpenseImportSummaryResponse {
  jobId: number;
  totalRows: number;
  importedRows: number;
  skippedRows: number;
  failedRows: number;
}

export interface ExpenseImportStatusResponse {
  jobId: number;
  status: string;
  totalRows: number;
  validRows: number;
  invalidRows: number;
  duplicateCount: number;
  summary: ExpenseImportSummaryResponse | null;
}

export async function previewExpenseImport(
  request: ExpenseImportPreviewRequest,
): Promise<ApiResult<ExpenseImportPreviewResponse, ErrorResponse>> {
  const formData = new FormData();
  formData.append("file", request.file);

  const response = await fetch(`${getApiBaseUrl()}/api/expense-imports/preview`, {
    method: "POST",
    headers: authHeaders({ json: false }),
    body: formData,
  });

  if (response.ok) {
    return {
      ok: true,
      status: response.status,
      data: (await response.json()) as ExpenseImportPreviewResponse,
    };
  }

  return {
    ok: false,
    status: response.status,
    error: await parseError(response),
  };
}

export async function confirmExpenseImport(
  jobId: number,
  request: ConfirmExpenseImportRequest,
): Promise<ApiResult<ExpenseImportSummaryResponse, ErrorResponse>> {
  const response = await fetch(
    `${getApiBaseUrl()}/api/expense-imports/${jobId}/confirm`,
    {
      method: "POST",
      headers: authHeaders({ json: true }),
      body: JSON.stringify(request),
    },
  );

  if (response.ok) {
    return {
      ok: true,
      status: response.status,
      data: (await response.json()) as ExpenseImportSummaryResponse,
    };
  }

  return {
    ok: false,
    status: response.status,
    error: await parseError(response),
  };
}

export async function getExpenseImportStatus(
  jobId: number,
): Promise<ApiResult<ExpenseImportStatusResponse, ErrorResponse>> {
  const response = await fetch(
    `${getApiBaseUrl()}/api/expense-imports/${jobId}/status`,
    {
      headers: authHeaders({ json: false }),
    },
  );

  if (response.ok) {
    return {
      ok: true,
      status: response.status,
      data: (await response.json()) as ExpenseImportStatusResponse,
    };
  }

  return {
    ok: false,
    status: response.status,
    error: await parseError(response),
  };
}

export async function deleteExpenseImport(
  jobId: number,
): Promise<ApiResult<void, ErrorResponse>> {
  const response = await fetch(`${getApiBaseUrl()}/api/expense-imports/${jobId}`, {
    method: "DELETE",
    headers: authHeaders({ json: false }),
  });

  if (response.ok) {
    return {
      ok: true,
      status: response.status,
    };
  }

  return {
    ok: false,
    status: response.status,
    error: await parseError(response),
  };
}
