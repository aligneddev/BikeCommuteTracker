import path from "path";
import { fileURLToPath } from "url";
import { test, expect, useMock } from "../../helpers/codevalid-test.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const receipt2MbPngPath = path.resolve(__dirname, "../../mock/fixtures/receipt-2mb.png");

test("Save expense with receipt and see it in list", async ({ page }) => {
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("POST /api/expenses", "with_receipt");
  await useMock("GET /api/expenses", "with_receipt");

  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.goto("/expenses/entry");
  await expect(page.getByRole("heading", { name: "Record Expense" })).toBeVisible();

  await page.getByLabel("Expense Date").fill("2026-04-15");
  await page.getByLabel("Amount").fill("45.50");
  await page.getByLabel("Note").fill("Chain and cassette replacement");
  await page.getByLabel("Receipt").setInputFiles(receipt2MbPngPath);

  await page.getByRole("button", { name: "Record Expense" }).click();

  await expect(
    page.getByRole("main").getByRole("status").filter({ hasText: /expense recorded successfully/i })
  ).toBeVisible();

  await page.goto("/expenses/history");
  await expect(page.getByRole("heading", { name: "Expense History" })).toBeVisible();

  const table = page.getByRole("table", { name: "Expense history table" });
  const row = table.getByRole("row").filter({ hasText: "Chain and cassette replacement" });
  await expect(row).toBeVisible();
  await expect(row.getByRole("cell").nth(0)).toHaveText(/Apr 15, 2026|15 Apr 2026/);
  await expect(row.getByRole("cell").nth(1)).toHaveText("$45.50");
  await expect(row.getByRole("cell").nth(2)).toHaveText("Chain and cassette replacement");
  await expect(row.getByRole("link", { name: "View receipt" })).toBeVisible();

  console.log("CODEVALID_TEST_ASSERTION_OK:api_37441830_2");
});
