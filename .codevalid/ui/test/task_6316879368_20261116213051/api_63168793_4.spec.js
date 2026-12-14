import { test, expect, useMock } from "../../helpers/codevalid-test.js";

const FIVE_MB = 5 * 1024 * 1024;

function buildSizedCsv(targetBytes) {
  const prefix = 'Date,Amount,Note,Extra\n2026-03-01,10.00,Valid,"';
  const suffix = '"\n';
  const padLen = targetBytes - Buffer.byteLength(prefix, "utf-8") - Buffer.byteLength(suffix, "utf-8");
  return Buffer.concat([
    Buffer.from(prefix, "utf-8"),
    Buffer.alloc(padLen, "a"),
    Buffer.from(suffix, "utf-8"),
  ]);
}

async function loginAsRider(page) {
  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("4821");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
}

test("api_63168793_4: CSV file size limit of 5 MB is enforced", async ({ page }) => {
  await useMock("POST /api/expense-imports/preview", "exact_5mb");
  await useMock("GET /api/expenses", "default");

  await loginAsRider(page);
  await page.goto("/expenses/import");
  await expect(page.getByRole("heading", { name: "Import Expenses" })).toBeVisible();

  const fileInput = page.getByLabel("Select CSV file");
  const previewSection = page.getByRole("region", { name: "Expense import preview" });

  // Upload a CSV file of exactly 5 MB
  await fileInput.setInputFiles({
    name: "exact-5mb.csv",
    mimeType: "text/csv",
    buffer: buildSizedCsv(FIVE_MB),
  });
  await page.getByRole("button", { name: "Preview Import" }).click();

  await expect(previewSection).toBeVisible();
  await expect(previewSection.getByText("Total rows: 1")).toBeVisible();
  await expect(previewSection.getByText("Valid rows: 1")).toBeVisible();

  // Upload a CSV file just over 5 MB (5 MB + 1 byte)
  await fileInput.setInputFiles({
    name: "over-5mb.csv",
    mimeType: "text/csv",
    buffer: buildSizedCsv(FIVE_MB + 1),
  });

  const alert = page.getByRole("alert");
  await expect(alert).toBeVisible();
  await expect(alert).toHaveText("Please upload a .csv file.");
  await expect(previewSection).toHaveCount(0);

  // Verify no expenses were created
  await page.getByRole("navigation", { name: "Main navigation" }).getByRole("link", { name: "Expense History" }).click();
  await expect(page).toHaveURL(/\/expenses\/history$/);
  await expect(page.getByText("No expenses found.")).toBeVisible();

  console.log("CODEVALID_TEST_ASSERTION_OK:api_63168793_4");
});
