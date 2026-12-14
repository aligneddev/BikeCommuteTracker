import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("api_77015292_6: Tiles show zero for periods without rides", async ({ page }) => {
  // Given: rider has rides only in previous years
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("GET /api/bikes", "default");
  await useMock("GET /api/rides/history", "previous_years_only");

  // When: sign in and navigate to /rides/history
  await page.goto("/login");
  await page.getByLabel("Name").fill("Rider A");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.getByRole("link", { name: "Ride History" }).click();
  await expect(page).toHaveURL(/\/rides\/history$/);
  await expect(page.getByRole("heading", { name: "Ride History", level: 1 })).toBeVisible();

  // Then: this-month and this-year tiles display 0 while all-time displays the sum of all rides
  const thisMonthTile = page.getByRole("article", { name: "This Month summary" });
  const thisYearTile = page.getByRole("article", { name: "This Year summary" });
  const allTimeTile = page.getByRole("article", { name: "All Time summary" });
  const visibleTotal = page.getByRole("region", { name: "Visible total miles" });

  await expect(thisMonthTile.getByText("0.0 mi")).toBeVisible();
  await expect(thisMonthTile.getByText("0 rides")).toBeVisible();

  await expect(thisYearTile.getByText("0.0 mi")).toBeVisible();
  await expect(thisYearTile.getByText("0 rides")).toBeVisible();

  await expect(allTimeTile.getByText("42.5 mi")).toBeVisible();
  await expect(allTimeTile.getByText("2 rides")).toBeVisible();

  await expect(visibleTotal.getByText("42.5 mi")).toBeVisible();

  const table = page.getByRole("table", { name: "Ride history table" });
  const rows = table.locator("tbody").getByRole("row");
  await expect(rows).toHaveCount(2);
  await expect(rows.nth(0).getByRole("cell").nth(0)).toHaveText("Jul 10, 2025");
  await expect(rows.nth(0).getByRole("cell").nth(1)).toHaveText("22.5 mi");
  await expect(rows.nth(1).getByRole("cell").nth(0)).toHaveText("Sep 20, 2024");
  await expect(rows.nth(1).getByRole("cell").nth(1)).toHaveText("20.0 mi");

  console.log("CODEVALID_TEST_ASSERTION_OK:api_77015292_6");
});
