import { test, expect, useMock } from "../../helpers/codevalid-test.js";

async function loginAsRider(page) {
  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("4821");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
}

test("api_63168793_7: Missing Note column imports expenses with empty notes", async ({ page }) => {
  await useMock("POST /api/expense-imports/preview", "no_note_column");
  await useMock("POST /api/expense-imports/:jobId/confirm", "no_note_column");
  await useMock("DELETE /api/expense-imports/:jobId", "default");
  await useMock("GET /api/expenses", "default");

  await loginAsRider(page);
  await page.goto("/expenses/import");
  await expect(page.getByRole("heading", { name: "Import Expenses" })).toBeVisible();

  const csvContent = [
    "Date,Amount",
    "2026-04-02,18.25",
    "2026-04-10,62.00",
    "",
  ].join("\n");

  await page.getByLabel("Select CSV file").setInputFiles({
    name: "no-note.csv",
    mimeType: "text/csv",
    buffer: Buffer.from(csvContent, "utf-8"),
  });
  await page.getByRole("button", { name: "Preview Import" }).click();

  const previewSection = page.getByRole("region", { name: "Expense import preview" });
  await expect(previewSection).toBeVisible();
  await expect(previewSection.getByText("Total rows: 2")).toBeVisible();
  await expect(previewSection.getByText("Valid rows: 2")).toBeVisible();
  await expect(previewSection.getByText("Invalid rows: 0")).toBeVisible();

  await useMock("GET /api/expenses", "imported_no_notes");
  await previewSection.getByRole("button", { name: "Confirm Import" }).click();

  await expect(page.getByRole("heading", { name: "Import complete" })).toBeVisible();
  await expect(page.getByText("Imported rows: 2")).toBeVisible();

  await page.getByRole("link", { name: "Back to Expense History" }).click();
  await expect(page).toHaveURL(/\/expenses\/history$/);

  const historyTable = page.getByRole("table", { name: "Expense history table" });
  await expect(historyTable.locator("tbody tr")).toHaveCount(2);

  const firstRow = historyTable.locator("tbody tr").filter({ hasText: "$18.25" });
  await expect(firstRow.locator("td").nth(0)).toHaveText("Apr 2, 2026");
  await expect(firstRow.locator("td").nth(1)).toHaveText("$18.25");
  await expect(firstRow.locator("td").nth(2)).toHaveText("");
  await expect(firstRow.locator("td").nth(3)).toHaveText("No");

  const secondRow = historyTable.locator("tbody tr").filter({ hasText: "$62.00" });
  await expect(secondRow.locator("td").nth(0)).toHaveText("Apr 10, 2026");
  await expect(secondRow.locator("td").nth(1)).toHaveText("$62.00");
  await expect(secondRow.locator("td").nth(2)).toHaveText("");
  await expect(secondRow.locator("td").nth(3)).toHaveText("No");

  console.log("CODEVALID_TEST_ASSERTION_OK:api_63168793_7");
});
