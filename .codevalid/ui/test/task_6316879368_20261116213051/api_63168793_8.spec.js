import { test, expect, useMock } from "../../helpers/codevalid-test.js";

async function loginAsRider(page) {
  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("4821");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
}

test("api_63168793_8: Header-only file reports no expense data", async ({ page }) => {
  await useMock("POST /api/expense-imports/preview", "header_only");

  await loginAsRider(page);
  await page.goto("/expenses/import");
  await expect(page.getByRole("heading", { name: "Import Expenses" })).toBeVisible();

  await page.getByLabel("Select CSV file").setInputFiles({
    name: "header-only.csv",
    mimeType: "text/csv",
    buffer: Buffer.from("Date,Amount,Note\n", "utf-8"),
  });
  await page.getByRole("button", { name: "Preview Import" }).click();

  await expect(page.getByText("No expense data found in the uploaded file.")).toBeVisible();

  const confirmButton = page.getByRole("button", { name: "Confirm Import" });
  if ((await confirmButton.count()) > 0) {
    await expect(confirmButton).toBeDisabled();
  }

  console.log("CODEVALID_TEST_ASSERTION_OK:api_63168793_8");
});
