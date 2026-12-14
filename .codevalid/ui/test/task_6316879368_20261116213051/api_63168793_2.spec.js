import { test, expect, useMock } from "../../helpers/codevalid-test.js";

async function loginAsRider(page) {
  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("4821");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
}

test("api_63168793_2: Uploading a preview creates no expenses before confirmation", async ({ page }) => {
  await useMock("GET /api/expenses", "existing_one");
  await useMock("POST /api/expense-imports/preview", "default");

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
    name: "expenses-preview-only.csv",
    mimeType: "text/csv",
    buffer: Buffer.from(csvContent, "utf-8"),
  });
  await page.getByRole("button", { name: "Preview Import" }).click();

  const previewSection = page.getByRole("region", { name: "Expense import preview" });
  await expect(previewSection).toBeVisible();
  await expect(previewSection.getByText("Total rows: 3")).toBeVisible();
  await expect(previewSection.getByText("Valid rows: 3")).toBeVisible();
  await expect(previewSection.getByRole("button", { name: "Confirm Import" })).toBeEnabled();

  // Navigate to Expense History without confirming
  await page.getByRole("navigation", { name: "Main navigation" }).getByRole("link", { name: "Expense History" }).click();
  await expect(page).toHaveURL(/\/expenses\/history$/);

  const historyTable = page.getByRole("table", { name: "Expense history table" });
  await expect(historyTable.locator("tbody tr")).toHaveCount(1);

  const existingRow = historyTable.locator("tbody tr").first();
  await expect(existingRow.locator("td").nth(0)).toHaveText("Jan 15, 2026");
  await expect(existingRow.locator("td").nth(1)).toHaveText("$35.50");
  await expect(existingRow.locator("td").nth(2)).toHaveText("Pre-existing service");

  await expect(historyTable).not.toContainText("Chain lube");
  await expect(historyTable).not.toContainText("Brake pads");
  await expect(historyTable).not.toContainText("Tube");

  console.log("CODEVALID_TEST_ASSERTION_OK:api_63168793_2");
});
