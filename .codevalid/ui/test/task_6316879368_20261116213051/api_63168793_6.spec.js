import { test, expect, useMock } from "../../helpers/codevalid-test.js";

async function loginAsRider(page) {
  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("4821");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
}

test("api_63168793_6: Missing required columns are reported by name", async ({ page }) => {
  await loginAsRider(page);
  await page.goto("/expenses/import");
  await expect(page.getByRole("heading", { name: "Import Expenses" })).toBeVisible();

  const fileInput = page.getByLabel("Select CSV file");
  const previewButton = page.getByRole("button", { name: "Preview Import" });
  const alert = page.getByRole("alert");
  const previewSection = page.getByRole("region", { name: "Expense import preview" });

  // First upload: Date and Note present, Amount missing
  await useMock("POST /api/expense-imports/preview", "missing_amount");
  await fileInput.setInputFiles({
    name: "missing-amount.csv",
    mimeType: "text/csv",
    buffer: Buffer.from("Date,Note\n2026-03-10,Chain lube\n", "utf-8"),
  });
  await previewButton.click();

  await expect(alert).toBeVisible();
  await expect(alert).toContainText(/Amount/i);
  await expect(previewSection).toHaveCount(0);

  // Second upload: both Date and Amount missing
  await useMock("POST /api/expense-imports/preview", "missing_date_and_amount");
  await fileInput.setInputFiles({
    name: "missing-both.csv",
    mimeType: "text/csv",
    buffer: Buffer.from("Note,Category\nChain lube,Maintenance\n", "utf-8"),
  });
  await previewButton.click();

  await expect(alert).toBeVisible();
  await expect(alert).toContainText(/Date/i);
  await expect(alert).toContainText(/Amount/i);
  await expect(previewSection).toHaveCount(0);

  console.log("CODEVALID_TEST_ASSERTION_OK:api_63168793_6");
});
