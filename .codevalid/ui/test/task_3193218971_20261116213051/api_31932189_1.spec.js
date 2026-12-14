import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("api_31932189_1: Rider opens expense history and sees own expenses newest first", async ({
  page,
}) => {
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("GET /api/expenses", "default");

  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard/);

  await page.goto("/expenses/history");

  const table = page.getByRole("table", { name: "Expense history table" });
  await expect(table).toBeVisible();

  const rows = table.locator("tbody tr");
  await expect(rows).toHaveCount(3);

  await expect(rows.nth(0)).toContainText("Apr 18, 2026");
  await expect(rows.nth(0)).toContainText("$45.00");
  await expect(rows.nth(0)).toContainText("Replacement rear tire");

  await expect(rows.nth(1)).toContainText("Apr 12, 2026");
  await expect(rows.nth(1)).toContainText("$18.50");
  await expect(rows.nth(1)).toContainText("Chain lubricant and brush");

  await expect(rows.nth(2)).toContainText("Apr 5, 2026");
  await expect(rows.nth(2)).toContainText("$11.50");
  await expect(rows.nth(2)).toContainText("Spare inner tube");

  await expect(page.getByText("Total: $75.00")).toBeVisible();

  console.log("CODEVALID_TEST_ASSERTION_OK:api_31932189_1");
});
