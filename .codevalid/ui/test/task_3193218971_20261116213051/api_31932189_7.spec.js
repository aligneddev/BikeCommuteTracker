import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("api_31932189_7: Filter not applied until confirmed", async ({ page }) => {
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("GET /api/expenses", "range_unfiltered");

  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard/);

  await page.goto("/expenses/history");

  const table = page.getByRole("table", { name: "Expense history table" });
  const rows = table.locator("tbody tr");
  await expect(rows).toHaveCount(5);
  await expect(page.getByText("Total: $150.00")).toBeVisible();

  // Switch mock so an unintended auto-fetch on input change would visibly alter the list
  await useMock("GET /api/expenses", "range_filtered");

  await page.getByLabel("From", { exact: true }).fill("2026-04-10");
  await page.getByLabel("To", { exact: true }).fill("2026-04-20");
  await page.waitForTimeout(300);

  await expect(rows).toHaveCount(5);
  await expect(table).toContainText("Before range expense");
  await expect(table).toContainText("After range expense");
  await expect(page.getByText("Total: $150.00")).toBeVisible();

  console.log("CODEVALID_TEST_ASSERTION_OK:api_31932189_7");
});
