import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("api_77015292_9: Optional columns stay empty when not recorded", async ({ page }) => {
  // Given: rider has one ride with only date and miles and another with date, miles, duration, and temperature
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("GET /api/bikes", "default");
  await useMock("GET /api/rides/history", "optional_columns");

  // When: sign in and open /rides/history
  await page.goto("/login");
  await page.getByLabel("Name").fill("Rider A");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.getByRole("link", { name: "Ride History" }).click();
  await expect(page).toHaveURL(/\/rides\/history$/);
  await expect(page.getByRole("heading", { name: "Ride History", level: 1 })).toBeVisible();

  // Then: first row shows date and miles with no recorded duration or temperature; second row displays all four
  const table = page.getByRole("table", { name: "Ride history table" });
  const rows = table.locator("tbody").getByRole("row");
  await expect(rows).toHaveCount(2);

  const firstRowCells = rows.nth(0).getByRole("cell");
  await expect(firstRowCells.nth(0)).toHaveText("Dec 14, 2026");
  await expect(firstRowCells.nth(1)).toHaveText("8.0 mi");
  await expect(firstRowCells.nth(2)).toHaveText("N/A");
  await expect(firstRowCells.nth(2)).not.toContainText("min");
  await expect(firstRowCells.nth(3)).toHaveText("N/A");
  await expect(firstRowCells.nth(3)).not.toContainText("°F");

  const secondRowCells = rows.nth(1).getByRole("cell");
  await expect(secondRowCells.nth(0)).toHaveText("Dec 13, 2026");
  await expect(secondRowCells.nth(1)).toHaveText("12.5 mi");
  await expect(secondRowCells.nth(2)).toHaveText("42 min");
  await expect(secondRowCells.nth(3)).toHaveText("66°F");

  console.log("CODEVALID_TEST_ASSERTION_OK:api_77015292_9");
});
