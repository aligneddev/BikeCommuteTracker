import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("Rider opens expense entry from navigation menu", async ({ page }) => {
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");

  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  const nav = page.getByRole("navigation", { name: "Main navigation" });
  const expenseEntryLink = nav.getByRole("link", { name: "Record Expense" });
  await expect(expenseEntryLink).toBeVisible();
  await expenseEntryLink.click();

  await expect(page).toHaveURL(/\/expenses\/entry$/);
  await expect(page.getByRole("heading", { name: "Record Expense" })).toBeVisible();
  await expect(page.getByLabel("Expense Date")).toBeVisible();
  await expect(page.getByLabel("Amount")).toBeVisible();
  await expect(page.getByLabel("Note")).toBeVisible();
  await expect(page.getByLabel("Receipt")).toBeVisible();

  console.log("CODEVALID_TEST_ASSERTION_OK:api_37441830_1");
});
