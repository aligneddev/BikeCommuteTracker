import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("api_31932189_2: Expense history reachable from navigation and consistent with ride history", async ({
  page,
}) => {
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("GET /api/bikes", "default");
  await useMock("GET /api/rides/history", "default");
  await useMock("GET /api/expenses", "default");

  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard/);

  const nav = page.getByRole("navigation", { name: "Main navigation" });
  await expect(nav).toBeVisible();

  // Check Ride History first to establish the reference layout and behaviour
  await nav.getByRole("link", { name: "Ride History" }).click();
  await expect(page).toHaveURL(/\/rides\/history/);
  await expect(page.getByRole("heading", { name: "Ride History" })).toBeVisible();
  await expect(page.getByLabel("From", { exact: true })).toBeVisible();
  await expect(page.getByLabel("To", { exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "Apply Filter" })).toBeVisible();
  await expect(page.getByRole("table", { name: "Ride history table" })).toBeVisible();

  // Navigate to Expense History from the navigation menu
  const expenseHistoryLink = nav.getByRole("link", { name: "Expense History" });
  await expect(expenseHistoryLink).toBeVisible();
  await expenseHistoryLink.click();

  await expect(page).toHaveURL(/\/expenses\/history/);
  await expect(page.getByRole("heading", { name: "Expense History" })).toBeVisible();
  await expect(page.getByLabel("From", { exact: true })).toBeVisible();
  await expect(page.getByLabel("To", { exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "Apply Filter" })).toBeVisible();
  await expect(page.getByText("Total: $75.00")).toBeVisible();

  const expenseTable = page.getByRole("table", { name: "Expense history table" });
  await expect(expenseTable).toBeVisible();
  await expect(expenseTable.getByRole("columnheader", { name: "Date" })).toBeVisible();
  await expect(expenseTable.getByRole("columnheader", { name: "Amount" })).toBeVisible();
  await expect(expenseTable.getByRole("columnheader", { name: "Notes" })).toBeVisible();
  await expect(expenseTable.getByRole("columnheader", { name: "Receipt" })).toBeVisible();
  await expect(expenseTable.getByRole("columnheader", { name: "Actions" })).toBeVisible();

  // Consistent inline edit behaviour
  const firstRow = expenseTable.locator("tbody tr").first();
  await expect(firstRow.getByRole("button", { name: "Edit expense" })).toBeVisible();
  await expect(firstRow.getByRole("button", { name: "Delete expense" })).toBeVisible();
  await firstRow.getByRole("button", { name: "Edit expense" }).click();
  await expect(firstRow.getByRole("button", { name: "Save" })).toBeVisible();
  await expect(firstRow.getByRole("button", { name: "Cancel" })).toBeVisible();
  await firstRow.getByRole("button", { name: "Cancel" }).click();

  console.log("CODEVALID_TEST_ASSERTION_OK:api_31932189_2");
});
