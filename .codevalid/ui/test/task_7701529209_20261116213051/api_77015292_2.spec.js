import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("api_77015292_2: Unauthenticated user cannot open History", async ({ page }) => {
  // Given: no user is signed in
  await useMock("GET /health", "default");
  await useMock("GET /api/rides/history", "unauthorized");

  // When: visitor navigates directly to /rides/history
  await page.goto("/rides/history");

  // Then: user is redirected to /login and no ride history rows or mileage summaries are displayed
  await expect(page).toHaveURL(/\/login$/);
  await expect(page.getByRole("heading", { name: "Commute Bike Tracker" })).toBeVisible();
  await expect(page.getByRole("button", { name: "Log in" })).toBeVisible();

  await expect(page.getByRole("heading", { name: "Ride History" })).toHaveCount(0);
  await expect(page.getByRole("region", { name: "Ride summaries" })).toHaveCount(0);
  await expect(page.getByRole("table", { name: "Ride history table" })).toHaveCount(0);

  console.log("CODEVALID_TEST_ASSERTION_OK:api_77015292_2");
});
