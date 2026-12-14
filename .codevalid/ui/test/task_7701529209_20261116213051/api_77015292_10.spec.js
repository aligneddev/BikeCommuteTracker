import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test.use({ timezoneId: "America/New_York" });

test("api_77015292_10: Ride date shows the originally entered local time", async ({ page }) => {
  // Given: rider has rides entered near midnight local time (23:58 crosses UTC midnight in America/New_York)
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("GET /api/bikes", "default");
  await useMock("GET /api/rides/history", "midnight_boundary");

  // When: sign in and open /rides/history
  await page.goto("/login");
  await page.getByLabel("Name").fill("Rider A");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.getByRole("link", { name: "Ride History" }).click();
  await expect(page).toHaveURL(/\/rides\/history$/);
  await expect(page.getByRole("heading", { name: "Ride History", level: 1 })).toBeVisible();

  // Then: each ride displays the date exactly as originally entered in local time without shifting to an adjacent day
  const table = page.getByRole("table", { name: "Ride history table" });
  const rows = table.locator("tbody").getByRole("row");
  await expect(rows).toHaveCount(2);

  const lateNightCells = rows.nth(0).getByRole("cell");
  await expect(lateNightCells.nth(0)).toHaveText("Mar 15, 2026");
  await expect(lateNightCells.nth(1)).toHaveText("6.4 mi");

  const earlyMorningCells = rows.nth(1).getByRole("cell");
  await expect(earlyMorningCells.nth(0)).toHaveText("Mar 16, 2026");
  await expect(earlyMorningCells.nth(1)).toHaveText("4.2 mi");

  console.log("CODEVALID_TEST_ASSERTION_OK:api_77015292_10");
});
