import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("api_31932189_8: Visible total reflects only filtered expenses", async ({
  page,
}) => {
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("GET /api/expenses", "totals_unfiltered");

  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard/);

  await page.goto("/expenses/history");

  const table = page.getByRole("table", { name: "Expense history table" });
  const rows = table.locator("tbody tr");
  await expect(rows).toHaveCount(3);
  await expect(page.getByText("Total: $60.00")).toBeVisible();

  await page.getByLabel("From", { exact: true }).fill("2026-04-10");
  await page.getByLabel("To", { exact: true }).fill("2026-04-15");

  await useMock("GET /api/expenses", "totals_filtered");

  const filterRequestPromise = page.waitForRequest(
    (req) =>
      req.method() === "GET" &&
      req.url().includes("/api/expenses") &&
      req.url().includes("startDate=2026-04-10") &&
      req.url().includes("endDate=2026-04-15"),
  );
  await page.getByRole("button", { name: "Apply Filter" }).click();
  await filterRequestPromise;

  await expect(rows).toHaveCount(2);
  await expect(table).toContainText("$20.00");
  await expect(table).toContainText("$10.00");
  await expect(table).not.toContainText("$30.00");
  await expect(page.getByText("Filtered total: $30.00")).toBeVisible();
  await expect(page.getByText("$60.00")).toHaveCount(0);

  console.log("CODEVALID_TEST_ASSERTION_OK:api_31932189_8");
});
