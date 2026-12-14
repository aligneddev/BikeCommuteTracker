import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("Unsupported receipt format rejected and form data kept", async ({ page }) => {
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("POST /api/expenses", "default");

  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.goto("/expenses/entry");
  await expect(page.getByRole("heading", { name: "Record Expense" })).toBeVisible();

  await page.getByLabel("Expense Date").fill("2026-04-15");
  await page.getByLabel("Amount").fill("32.50");
  await page.getByLabel("Note").fill("New commuter tires");

  await page.getByLabel("Receipt").setInputFiles({
    name: "receipt.gif",
    mimeType: "image/gif",
    buffer: Buffer.from("GIF89a\x01\x00\x01\x00\x00\x00\x00;"),
  });

  const receiptAlert = page.getByRole("alert").filter({
    hasText: /JPEG, PNG, WEBP, or PDF.*5 MB/i,
  });
  await expect(receiptAlert).toBeVisible();
  await expect(page.getByLabel("Expense Date")).toHaveValue("2026-04-15");
  await expect(page.getByLabel("Amount")).toHaveValue("32.50");
  await expect(page.getByLabel("Note")).toHaveValue("New commuter tires");

  console.log("CODEVALID_TEST_ASSERTION_OK:api_37441830_8");
});
