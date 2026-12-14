import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("api_31932189_3: Each expense entry shows date, amount, note preview and receipt indicator", async ({
  page,
}) => {
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("GET /api/expenses", "receipt_pair");

  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard/);

  await page.goto("/expenses/history");

  const table = page.getByRole("table", { name: "Expense history table" });
  await expect(table).toBeVisible();

  const rows = table.locator("tbody tr");
  await expect(rows).toHaveCount(2);

  // Entry with receipt attached
  const withReceiptRow = rows.nth(0);
  await expect(withReceiptRow.getByRole("cell").nth(0)).toHaveText("Apr 18, 2026");
  await expect(withReceiptRow.getByRole("cell").nth(1)).toHaveText("$32.50");
  await expect(withReceiptRow.getByRole("cell").nth(2)).toContainText("Front brake pads");
  await expect(withReceiptRow.getByRole("link", { name: "View receipt" })).toBeVisible();
  await expect(withReceiptRow.getByRole("button", { name: "Download receipt" })).toBeVisible();

  // Entry without receipt attached
  const withoutReceiptRow = rows.nth(1);
  await expect(withoutReceiptRow.getByRole("cell").nth(0)).toHaveText("Apr 14, 2026");
  await expect(withoutReceiptRow.getByRole("cell").nth(1)).toHaveText("$14.25");
  await expect(withoutReceiptRow.getByRole("cell").nth(2)).toContainText("Patch kit");
  await expect(withoutReceiptRow.getByRole("cell").nth(3)).toHaveText("No");
  await expect(withoutReceiptRow.getByRole("link", { name: "View receipt" })).toHaveCount(0);

  console.log("CODEVALID_TEST_ASSERTION_OK:api_31932189_3");
});
