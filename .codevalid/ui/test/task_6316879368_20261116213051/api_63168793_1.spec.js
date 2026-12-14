import { test, expect, useMock } from "../../helpers/codevalid-test.js";

async function loginAsRider(page) {
  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("4821");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
}

test("api_63168793_1: Rider imports a valid CSV through preview and confirmation", async ({ page }) => {
  await useMock("POST /api/expense-imports/preview", "default");
  await useMock("POST /api/expense-imports/:jobId/confirm", "default");
  await useMock("DELETE /api/expense-imports/:jobId", "default");
  await useMock("GET /api/expenses", "default");

  await loginAsRider(page);
  await page.goto("/expenses/import");
  await expect(page.getByRole("heading", { name: "Import Expenses" })).toBeVisible();

  const csvContent = [
    "Date,Amount,Note",
    "2026-03-01,12.50,Chain lube",
    "2026-03-05,45.00,Brake pads",
    "2026-03-09,8.75,Tube",
    "",
  ].join("\n");

  await page.getByLabel("Select CSV file").setInputFiles({
    name: "expenses-valid.csv",
    mimeType: "text/csv",
    buffer: Buffer.from(csvContent, "utf-8"),
  });
  await page.getByRole("button", { name: "Preview Import" }).click();

  const previewSection = page.getByRole("region", { name: "Expense import preview" });
  await expect(previewSection).toBeVisible();
  await expect(previewSection.getByText("Total rows: 3")).toBeVisible();
  await expect(previewSection.getByText("Valid rows: 3")).toBeVisible();
  await expect(previewSection.getByText("Invalid rows: 0")).toBeVisible();
  await expect(previewSection.getByText("Duplicate rows: 0")).toBeVisible();
  await expect(previewSection.locator(".expense-import-errors")).toHaveCount(0);
  await expect(previewSection.locator(".expense-import-duplicates")).toHaveCount(0);

  // Requirement: preview shows sample rows from the uploaded CSV before confirmation
  await expect(previewSection).toContainText("Chain lube");
  await expect(previewSection).toContainText("Brake pads");
  await expect(previewSection).toContainText("Tube");

  await useMock("GET /api/expenses", "imported_three");
  await previewSection.getByRole("button", { name: "Confirm Import" }).click();

  const summaryHeading = page.getByRole("heading", { name: "Import complete" });
  await expect(summaryHeading).toBeVisible();
  const summarySection = page.locator(".expense-import-summary");
  // Requirement: summary reports 3 processed, 3 imported, 0 skipped, 0 failed
  await expect(summarySection).toContainText(/processed.*3|3.*processed|total rows:\s*3/i);
  await expect(summarySection.getByText("Imported rows: 3")).toBeVisible();
  await expect(summarySection.getByText("Skipped rows: 0")).toBeVisible();
  await expect(summarySection.getByText("Failed rows: 0")).toBeVisible();

  await summarySection.getByRole("link", { name: "Back to Expense History" }).click();
  await expect(page).toHaveURL(/\/expenses\/history$/);

  const historyTable = page.getByRole("table", { name: "Expense history table" });
  await expect(historyTable.locator("tbody tr")).toHaveCount(3);

  const chainRow = historyTable.locator("tbody tr").filter({ hasText: "Chain lube" });
  await expect(chainRow.locator("td").nth(0)).toHaveText("Mar 1, 2026");
  await expect(chainRow.locator("td").nth(1)).toHaveText("$12.50");
  await expect(chainRow.locator("td").nth(2)).toHaveText("Chain lube");
  await expect(chainRow.locator("td").nth(3)).toHaveText("No");

  const brakeRow = historyTable.locator("tbody tr").filter({ hasText: "Brake pads" });
  await expect(brakeRow.locator("td").nth(0)).toHaveText("Mar 5, 2026");
  await expect(brakeRow.locator("td").nth(1)).toHaveText("$45.00");
  await expect(brakeRow.locator("td").nth(2)).toHaveText("Brake pads");
  await expect(brakeRow.locator("td").nth(3)).toHaveText("No");

  const tubeRow = historyTable.locator("tbody tr").filter({ hasText: "Tube" });
  await expect(tubeRow.locator("td").nth(0)).toHaveText("Mar 9, 2026");
  await expect(tubeRow.locator("td").nth(1)).toHaveText("$8.75");
  await expect(tubeRow.locator("td").nth(2)).toHaveText("Tube");
  await expect(tubeRow.locator("td").nth(3)).toHaveText("No");

  console.log("CODEVALID_TEST_ASSERTION_OK:api_63168793_1");
});
