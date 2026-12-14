import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("api_77015292_8: New rider sees zero tiles and empty grid", async ({ page }) => {
  // Given: authenticated new rider with no recorded rides
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("GET /api/bikes", "default");
  await useMock("GET /api/rides/history", "empty");

  // When: sign in and navigate to /rides/history
  await page.goto("/login");
  await page.getByLabel("Name").fill("Rider A");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.getByRole("link", { name: "Ride History" }).click();
  await expect(page).toHaveURL(/\/rides\/history$/);
  await expect(page.getByRole("heading", { name: "Ride History", level: 1 })).toBeVisible();

  // Then: all three summary tiles show 0, grid shows empty-state message, and visible total shows 0
  const thisMonthTile = page.getByRole("article", { name: "This Month summary" });
  const thisYearTile = page.getByRole("article", { name: "This Year summary" });
  const allTimeTile = page.getByRole("article", { name: "All Time summary" });
  const visibleTotal = page.getByRole("region", { name: "Visible total miles" });

  await expect(thisMonthTile.getByText("0.0 mi")).toBeVisible();
  await expect(thisMonthTile.getByText("0 rides")).toBeVisible();

  await expect(thisYearTile.getByText("0.0 mi")).toBeVisible();
  await expect(thisYearTile.getByText("0 rides")).toBeVisible();

  await expect(allTimeTile.getByText("0.0 mi")).toBeVisible();
  await expect(allTimeTile.getByText("0 rides")).toBeVisible();

  await expect(visibleTotal.getByText("0.0 mi")).toBeVisible();

  await expect(page.getByText("No rides found for this rider.")).toBeVisible();
  await expect(page.getByRole("table", { name: "Ride history table" })).toHaveCount(0);

  console.log("CODEVALID_TEST_ASSERTION_OK:api_77015292_8");
});
