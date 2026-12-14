import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("api_77015292_3: Rider sees only their own rides and totals", async ({ page }) => {
  // Given: Rider A and Rider B both have saved rides; history returns only Rider A's rides
  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("GET /api/bikes", "default");
  await useMock("GET /api/rides/history", "rider_a_only");

  // When: sign in as Rider A and open /rides/history
  await page.goto("/login");
  await page.getByLabel("Name").fill("Rider A");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.getByRole("link", { name: "Ride History" }).click();
  await expect(page).toHaveURL(/\/rides\/history$/);
  await expect(page.getByRole("heading", { name: "Ride History", level: 1 })).toBeVisible();

  // Then: signed-in user is Rider A, and tiles, total, and table include only Rider A's rides
  await expect(page.getByRole("button", { name: "Rider A" })).toBeVisible();

  const thisMonthTile = page.getByRole("article", { name: "This Month summary" });
  const thisYearTile = page.getByRole("article", { name: "This Year summary" });
  const allTimeTile = page.getByRole("article", { name: "All Time summary" });
  const visibleTotal = page.getByRole("region", { name: "Visible total miles" });

  await expect(thisMonthTile.getByText("16.0 mi")).toBeVisible();
  await expect(thisMonthTile.getByText("2 rides")).toBeVisible();
  await expect(thisYearTile.getByText("16.0 mi")).toBeVisible();
  await expect(thisYearTile.getByText("2 rides")).toBeVisible();
  await expect(allTimeTile.getByText("16.0 mi")).toBeVisible();
  await expect(allTimeTile.getByText("2 rides")).toBeVisible();
  await expect(visibleTotal.getByText("16.0 mi")).toBeVisible();

  const table = page.getByRole("table", { name: "Ride history table" });
  const rows = table.locator("tbody").getByRole("row");
  await expect(rows).toHaveCount(2);

  const firstRowCells = rows.nth(0).getByRole("cell");
  await expect(firstRowCells.nth(0)).toHaveText("Dec 14, 2026");
  await expect(firstRowCells.nth(1)).toHaveText("10.5 mi");
  await expect(firstRowCells.nth(2)).toHaveText("40 min");
  await expect(firstRowCells.nth(3)).toHaveText("65°F");

  const secondRowCells = rows.nth(1).getByRole("cell");
  await expect(secondRowCells.nth(0)).toHaveText("Dec 13, 2026");
  await expect(secondRowCells.nth(1)).toHaveText("5.5 mi");
  await expect(secondRowCells.nth(2)).toHaveText("20 min");
  await expect(secondRowCells.nth(3)).toHaveText("70°F");

  await expect(table.getByText("25.0 mi")).toHaveCount(0);
  await expect(table.getByText("30.0 mi")).toHaveCount(0);
  await expect(visibleTotal.getByText("55.0 mi")).toHaveCount(0);

  console.log("CODEVALID_TEST_ASSERTION_OK:api_77015292_3");
});
