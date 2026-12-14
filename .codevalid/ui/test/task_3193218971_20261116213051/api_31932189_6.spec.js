import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("api_31932189_6: Date range filter shows only expenses within inclusive range", async ({
  page,
}) => {
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("GET /api/expenses", "range_unfiltered");

  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard/);

  await page.goto("/expenses/history");

  const table = page.getByRole("table", { name: "Expense history table" });
  const rows = table.locator("tbody tr");
  await expect(rows).toHaveCount(5);

  await page.getByLabel("From", { exact: true }).fill("2026-04-10");
  await page.getByLabel("To", { exact: true }).fill("2026-04-20");

  await useMock("GET /api/expenses", "range_filtered");

  const filterRequestPromise = page.waitForRequest(
    (req) =>
      req.method() === "GET" &&
      req.url().includes("/api/expenses") &&
      req.url().includes("startDate=2026-04-10") &&
      req.url().includes("endDate=2026-04-20"),
  );
  await page.getByRole("button", { name: "Apply Filter" }).click();
  await filterRequestPromise;

  await expect(rows).toHaveCount(3);
  await expect(table).toContainText("On end date expense");
  await expect(table).toContainText("Inside range expense");
  await expect(table).toContainText("On start date expense");
  await expect(table).not.toContainText("Before range expense");
  await expect(table).not.toContainText("After range expense");

  console.log("CODEVALID_TEST_ASSERTION_OK:api_31932189_6");
});
