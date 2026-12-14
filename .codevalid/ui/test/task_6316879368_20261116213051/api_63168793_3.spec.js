import { test, expect, useMock } from "../../helpers/codevalid-test.js";

async function loginAsRider(page) {
  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("4821");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
}

test("api_63168793_3: Non-CSV file is rejected", async ({ page }) => {
  await useMock("GET /api/expenses", "default");

  await loginAsRider(page);
  await page.goto("/expenses/import");
  await expect(page.getByRole("heading", { name: "Import Expenses" })).toBeVisible();

  const fileInput = page.getByLabel("Select CSV file");
  const alert = page.getByRole("alert");
  const previewSection = page.getByRole("region", { name: "Expense import preview" });

  // Attempt to upload a .xlsx file
  await fileInput.setInputFiles({
    name: "expenses.xlsx",
    mimeType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    buffer: Buffer.from("Fake XLSX binary data", "utf-8"),
  });
  await expect(alert).toBeVisible();
  await expect(alert).toHaveText("Please upload a .csv file.");
  await expect(previewSection).toHaveCount(0);

  // Attempt to upload a .txt file
  await fileInput.setInputFiles({
    name: "expenses.txt",
    mimeType: "text/plain",
    buffer: Buffer.from("Date,Amount,Note\n2026-03-01,12.50,Chain lube\n", "utf-8"),
  });
  await expect(alert).toBeVisible();
  await expect(alert).toHaveText("Please upload a .csv file.");
  await expect(previewSection).toHaveCount(0);

  // Verify no expenses were created
  await page.getByRole("navigation", { name: "Main navigation" }).getByRole("link", { name: "Expense History" }).click();
  await expect(page).toHaveURL(/\/expenses\/history$/);
  await expect(page.getByText("No expenses found.")).toBeVisible();

  console.log("CODEVALID_TEST_ASSERTION_OK:api_63168793_3");
});
