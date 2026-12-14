import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("Save expense without note or receipt", async ({ page }) => {
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("POST /api/expenses", "default");
  await useMock("GET /api/expenses", "without_note_or_receipt");

  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.goto("/expenses/entry");
  await expect(page.getByRole("heading", { name: "Record Expense" })).toBeVisible();

  await page.getByLabel("Expense Date").fill("2026-04-16");
  await page.getByLabel("Amount").fill("18.25");
  await page.getByRole("button", { name: "Record Expense" }).click();

  await expect(
    page.getByRole("main").getByRole("status").filter({ hasText: /expense recorded successfully/i })
  ).toBeVisible();

  await page.goto("/expenses/history");
  await expect(page.getByRole("heading", { name: "Expense History" })).toBeVisible();

  const table = page.getByRole("table", { name: "Expense history table" });
  const row = table.getByRole("row").filter({ hasText: "$18.25" });
  await expect(row).toBeVisible();
  await expect(row.getByRole("cell").nth(0)).toHaveText(/Apr 16, 2026|16 Apr 2026/);
  await expect(row.getByRole("cell").nth(1)).toHaveText("$18.25");
  await expect(row.getByRole("cell").nth(2)).toHaveText("");
  await expect(row.getByRole("cell").nth(3)).toHaveText("No");
  await expect(row.getByRole("link", { name: "View receipt" })).toHaveCount(0);

  console.log("CODEVALID_TEST_ASSERTION_OK:api_37441830_3");
});
