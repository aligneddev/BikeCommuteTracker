import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("Zero or negative amount blocks save", async ({ page }) => {
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("POST /api/expenses", "default");

  let postExpenseCount = 0;
  page.on("request", (req) => {
    if (req.method() === "POST" && req.url().includes("/api/expenses")) {
      postExpenseCount += 1;
    }
  });

  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.goto("/expenses/entry");
  await expect(page.getByRole("heading", { name: "Record Expense" })).toBeVisible();

  await page.getByLabel("Expense Date").fill("2026-04-15");

  await page.getByLabel("Amount").fill("0");
  await page.getByRole("button", { name: "Record Expense" }).click();
  await expect(
    page.getByRole("alert").filter({ hasText: /amount must be greater than zero/i })
  ).toBeVisible();
  await expect(page.getByText(/expense recorded successfully/i)).toHaveCount(0);
  expect(postExpenseCount).toBe(0);

  await page.getByLabel("Amount").fill("-10");
  await page.getByRole("button", { name: "Record Expense" }).click();
  await expect(
    page.getByRole("alert").filter({ hasText: /amount must be greater than zero/i })
  ).toBeVisible();
  await expect(page.getByText(/expense recorded successfully/i)).toHaveCount(0);
  expect(postExpenseCount).toBe(0);

  await page.getByLabel("Amount").fill("0.01");
  await page.getByRole("button", { name: "Record Expense" }).click();
  await expect(
    page.getByRole("main").getByRole("status").filter({ hasText: /expense recorded successfully/i })
  ).toBeVisible();
  await expect(
    page.getByRole("alert").filter({ hasText: /amount must be greater than zero/i })
  ).toHaveCount(0);
  expect(postExpenseCount).toBe(1);

  console.log("CODEVALID_TEST_ASSERTION_OK:api_37441830_6");
});
