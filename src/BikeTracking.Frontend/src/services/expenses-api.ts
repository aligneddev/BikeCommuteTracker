import type { ApiResult, ErrorResponse } from "./users-api";
import { getApiBaseUrl } from "./api-config";
import { authHeaders, getUserId, parseError } from "./auth-session";

export interface RecordExpenseResponse {
  expenseId: number;
  riderId: number;
  savedAtUtc: string;
  receiptAttached: boolean;
  receiptError?: string;
}

export interface ExpenseHistoryRow {
  expenseId: number;
  expenseDate: string;
  amount: number;
  notes?: string;
  hasReceipt: boolean;
  version: number;
  createdAtUtc: string;
}

export interface ExpenseHistoryResponse {
  expenses: ExpenseHistoryRow[];
  totalAmount: number;
  expenseCount: number;
  generatedAtUtc: string;
}

export interface EditExpenseRequest {
  expenseDate: string;
  amount: number;
  notes?: string;
  expectedVersion: number;
}

export interface EditExpenseResponse {
  expenseId: number;
  savedAtUtc: string;
  newVersion: number;
}

export interface DeleteExpenseResponse {
  expenseId: number;
  deletedAtUtc: string;
}

function resolveReceiptDownloadName(
  expenseId: number,
  headers: Headers,
): string {
  const contentDisposition = headers.get("content-disposition");
  const filenameMatch = contentDisposition?.match(
    /filename\*?=(?:UTF-8''|"?)([^";]+)/i,
  );
  if (filenameMatch?.[1]) {
    return decodeURIComponent(filenameMatch[1].replace(/"/g, ""));
  }

  const contentType = headers.get("content-type")?.toLowerCase() ?? "";
  if (contentType.includes("pdf")) {
    return `expense-${expenseId}-receipt.pdf`;
  }

  if (contentType.includes("png")) {
    return `expense-${expenseId}-receipt.png`;
  }

  if (contentType.includes("webp")) {
    return `expense-${expenseId}-receipt.webp`;
  }

  return `expense-${expenseId}-receipt.jpg`;
}

function getAuthenticatedReceiptQuery(): string {
  const userId = getUserId();
  return userId ? `?userId=${encodeURIComponent(userId)}` : "";
}

export function getExpenseReceiptUrl(expenseId: number): string {
  return `${getApiBaseUrl()}/api/expenses/${expenseId}/receipt${getAuthenticatedReceiptQuery()}`;
}

export async function downloadExpenseReceipt(
  expenseId: number,
): Promise<ApiResult<{ fileName: string }, ErrorResponse>> {
  const response = await fetch(
    `${getApiBaseUrl()}/api/expenses/${expenseId}/receipt`,
    {
      headers: authHeaders({ json: false }),
    },
  );

  if (response.ok) {
    const blob = await response.blob();
    const fileName = resolveReceiptDownloadName(expenseId, response.headers);
    const objectUrl = URL.createObjectURL(blob);
    const link = document.createElement("a");

    link.href = objectUrl;
    link.download = fileName;
    document.body.append(link);
    link.click();
    link.remove();
    URL.revokeObjectURL(objectUrl);

    return {
      ok: true,
      status: response.status,
      data: { fileName },
    };
  }

  const parsedError = await parseError(response);

  return {
    ok: false,
    status: response.status,
    error: parsedError,
  };
}

export async function getExpenseHistory(
  startDate?: string,
  endDate?: string,
): Promise<ApiResult<ExpenseHistoryResponse, ErrorResponse>> {
  const params = new URLSearchParams();
  if (startDate) params.set("startDate", startDate);
  if (endDate) params.set("endDate", endDate);
  const qs = params.size > 0 ? `?${params.toString()}` : "";

  const response = await fetch(`${getApiBaseUrl()}/api/expenses${qs}`, {
    headers: authHeaders({ json: false }),
  });

  if (response.ok) {
    const data = (await response.json()) as ExpenseHistoryResponse;
    return { ok: true, status: response.status, data };
  }

  const parsedError = await parseError(response);
  return { ok: false, status: response.status, error: parsedError };
}

export async function editExpense(
  expenseId: number,
  request: EditExpenseRequest,
): Promise<ApiResult<EditExpenseResponse, ErrorResponse>> {
  const response = await fetch(`${getApiBaseUrl()}/api/expenses/${expenseId}`, {
    method: "PUT",
    headers: { ...authHeaders({ json: false }), "Content-Type": "application/json" },
    body: JSON.stringify(request),
  });

  if (response.ok) {
    const data = (await response.json()) as EditExpenseResponse;
    return { ok: true, status: response.status, data };
  }

  const parsedError = await parseError(response);
  return { ok: false, status: response.status, error: parsedError };
}

export async function deleteExpense(
  expenseId: number,
): Promise<ApiResult<DeleteExpenseResponse, ErrorResponse>> {
  const response = await fetch(`${getApiBaseUrl()}/api/expenses/${expenseId}`, {
    method: "DELETE",
    headers: authHeaders({ json: false }),
  });

  if (response.ok) {
    return { ok: true, status: response.status };
  }

  const parsedError = await parseError(response);
  return { ok: false, status: response.status, error: parsedError };
}

export async function uploadReceipt(
  expenseId: number,
  file: File,
): Promise<ApiResult<undefined, ErrorResponse>> {
  const formData = new FormData();
  formData.append("receipt", file);

  const response = await fetch(
    `${getApiBaseUrl()}/api/expenses/${expenseId}/receipt`,
    {
      method: "PUT",
      headers: authHeaders({ json: false }),
      body: formData,
    },
  );

  if (response.ok) {
    return { ok: true, status: response.status };
  }

  const parsedError = await parseError(response);
  return { ok: false, status: response.status, error: parsedError };
}

export async function deleteReceipt(
  expenseId: number,
): Promise<ApiResult<undefined, ErrorResponse>> {
  const response = await fetch(
    `${getApiBaseUrl()}/api/expenses/${expenseId}/receipt`,
    {
      method: "DELETE",
      headers: authHeaders({ json: false }),
    },
  );

  if (response.ok) {
    return { ok: true, status: response.status };
  }

  const parsedError = await parseError(response);
  return { ok: false, status: response.status, error: parsedError };
}

export async function recordExpense(
  formData: FormData,
): Promise<ApiResult<RecordExpenseResponse, ErrorResponse>> {
  const response = await fetch(`${getApiBaseUrl()}/api/expenses`, {
    method: "POST",
    headers: authHeaders({ json: false }),
    body: formData,
  });

  if (response.ok) {
    const data = (await response.json()) as RecordExpenseResponse;
    return {
      ok: true,
      status: response.status,
      data,
    };
  }

  const parsedError = await parseError(response);

  return {
    ok: false,
    status: response.status,
    error: parsedError,
  };
}
