import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("api_77015292_1: Rider views own ride history with tiles and grid", async ({ page }) => {
  // Given: authenticated rider has rides in the current month, earlier this year, and previous years
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("GET /api/bikes", "default");
  await useMock("GET /api/rides/history", "default");

  await page.goto("/login");
  await page.getByLabel("Name").fill("Rider A");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  // When: rider navigates to /rides/history
  await page.getByRole("link", { name: "Ride History" }).click();
  await expect(page).toHaveURL(/\/rides\/history$/);
  await expect(page.getByRole("heading", { name: "Ride History", level: 1 })).toBeVisible();

  // Then: three summary tiles show miles for this month, this year, and all time, each with a distinct static indicator
  const thisMonthTile = page.getByRole("article", { name: "This Month summary" });
  const thisYearTile = page.getByRole("article", { name: "This Year summary" });
  const allTimeTile = page.getByRole("article", { name: "All Time summary" });

  await expect(thisMonthTile).toBeVisible();
  await expect(thisMonthTile.locator(".mileage-summary-indicator-this-month")).toBeVisible();
  await expect(thisMonthTile.getByText("5.5 mi")).toBeVisible();
  await expect(thisMonthTile.getByText("1 ride")).toBeVisible();

  await expect(thisYearTile).toBeVisible();
  await expect(thisYearTile.locator(".mileage-summary-indicator-this-year")).toBeVisible();
  await expect(thisYearTile.getByText("12.8 mi")).toBeVisible();
  await expect(thisYearTile.getByText("2 rides")).toBeVisible();

  await expect(allTimeTile).toBeVisible();
  await expect(allTimeTile.locator(".mileage-summary-indicator-all-time")).toBeVisible();
  await expect(allTimeTile.getByText("22.8 mi")).toBeVisible();
  await expect(allTimeTile.getByText("3 rides")).toBeVisible();

  // And: the table lists all rides with date, miles, and recorded duration and temperature
  const table = page.getByRole("table", { name: "Ride history table" });
  await expect(table).toBeVisible();
  const rows = table.locator("tbody").getByRole("row");
  await expect(rows).toHaveCount(3);

  const monthRow = rows.nth(0).getByRole("cell");
  await expect(monthRow.nth(0)).toHaveText("Dec 14, 2026");
  await expect(monthRow.nth(1)).toHaveText("5.5 mi");
  await expect(monthRow.nth(2)).toHaveText("30 min");
  await expect(monthRow.nth(3)).toHaveText("62°F");

  const earlierYearRow = rows.nth(1).getByRole("cell");
  await expect(earlierYearRow.nth(0)).toHaveText("Jan 15, 2026");
  await expect(earlierYearRow.nth(1)).toHaveText("7.3 mi");
  await expect(earlierYearRow.nth(2)).toHaveText("N/A");
  await expect(earlierYearRow.nth(3)).toHaveText("N/A");

  const prevYearRow = rows.nth(2).getByRole("cell");
  await expect(prevYearRow.nth(0)).toHaveText("Jun 15, 2025");
  await expect(prevYearRow.nth(1)).toHaveText("10.0 mi");
  await expect(prevYearRow.nth(2)).toHaveText("55 min");
  await expect(prevYearRow.nth(3)).toHaveText("N/A");

  console.log("CODEVALID_TEST_ASSERTION_OK:api_77015292_1");
});
