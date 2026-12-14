import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("api_77015292_7: Month and year follow the rider's locale date", async ({ page }) => {
  // Given: browser system date is the first day of a new month with rides on the previous day and today
  await page.clock.setFixedTime(new Date("2026-04-01T09:00:00"));
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("GET /api/bikes", "default");
  await useMock("GET /api/rides/history", "month_boundary");

  // When: sign in and open /rides/history
  await page.goto("/login");
  await page.getByLabel("Name").fill("Rider A");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.getByRole("link", { name: "Ride History" }).click();
  await expect(page).toHaveURL(/\/rides\/history$/);
  await expect(page.getByRole("heading", { name: "Ride History", level: 1 })).toBeVisible();

  // Then: this-month tile counts only today's ride and this-year tile reflects the current locale year
  const thisMonthTile = page.getByRole("article", { name: "This Month summary" });
  const thisYearTile = page.getByRole("article", { name: "This Year summary" });
  const allTimeTile = page.getByRole("article", { name: "All Time summary" });

  await expect(thisMonthTile.getByText("6.0 mi")).toBeVisible();
  await expect(thisMonthTile.getByText("1 ride")).toBeVisible();

  await expect(thisYearTile.getByText("17.5 mi")).toBeVisible();
  await expect(thisYearTile.getByText("2 rides")).toBeVisible();

  await expect(allTimeTile.getByText("32.5 mi")).toBeVisible();
  await expect(allTimeTile.getByText("3 rides")).toBeVisible();

  const table = page.getByRole("table", { name: "Ride history table" });
  const rows = table.locator("tbody").getByRole("row");
  await expect(rows).toHaveCount(3);
  await expect(rows.nth(0).getByRole("cell").nth(0)).toHaveText("Apr 1, 2026");
  await expect(rows.nth(0).getByRole("cell").nth(1)).toHaveText("6.0 mi");
  await expect(rows.nth(1).getByRole("cell").nth(0)).toHaveText("Mar 31, 2026");
  await expect(rows.nth(1).getByRole("cell").nth(1)).toHaveText("11.5 mi");
  await expect(rows.nth(2).getByRole("cell").nth(0)).toHaveText("Dec 31, 2025");
  await expect(rows.nth(2).getByRole("cell").nth(1)).toHaveText("15.0 mi");

  console.log("CODEVALID_TEST_ASSERTION_OK:api_77015292_7");
});
