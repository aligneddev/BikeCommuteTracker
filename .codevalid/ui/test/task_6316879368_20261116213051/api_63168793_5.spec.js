import { test, expect, useMock } from "../../helpers/codevalid-test.js";

async function loginAsRider(page) {
  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("4821");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
}

test("api_63168793_5: Required headers are matched regardless of case", async ({ page }) => {
  await useMock("POST /api/expense-imports/preview", "case_insensitive_headers");

  await loginAsRider(page);
  await page.goto("/expenses/import");
  await expect(page.getByRole("heading", { name: "Import Expenses" })).toBeVisible();

  const csvContent = [
    "DATE,amount,note",
    "2026-03-10,22.40,Lights",
    "2026-03-12,15.00,Patch kit",
    "",
  ].join("\n");

  await page.getByLabel("Select CSV file").setInputFiles({
    name: "case-headers.csv",
    mimeType: "text/csv",
    buffer: Buffer.from(csvContent, "utf-8"),
  });
  await page.getByRole("button", { name: "Preview Import" }).click();

  await expect(page.getByRole("alert")).toHaveCount(0);

  const previewSection = page.getByRole("region", { name: "Expense import preview" });
  await expect(previewSection).toBeVisible();
  await expect(previewSection.getByText("Total rows: 2")).toBeVisible();
  await expect(previewSection.getByText("Valid rows: 2")).toBeVisible();
  await expect(previewSection.getByText("Invalid rows: 0")).toBeVisible();
  await expect(previewSection.getByText("Duplicate rows: 0")).toBeVisible();
  await expect(previewSection.getByRole("button", { name: "Confirm Import" })).toBeEnabled();

  console.log("CODEVALID_TEST_ASSERTION_OK:api_63168793_5");
});
