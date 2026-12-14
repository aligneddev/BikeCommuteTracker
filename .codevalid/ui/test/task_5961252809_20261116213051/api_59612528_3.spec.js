import { test, expect } from "../../helpers/codevalid-test.js";

test("Create User and Login are separate, linked pages", async ({ page }) => {
  await page.goto("/login");

  await expect(page.getByRole("heading", { name: "Log in" })).toBeVisible();
  await expect(page.getByRole("button", { name: "Log in" })).toBeVisible();
  await expect(page.getByRole("heading", { name: "Create account" })).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Create account" })).toHaveCount(0);

  await page.getByRole("link", { name: /create an account/i }).click();

  await expect(page).toHaveURL(/\/signup$/);
  await expect(page.getByRole("heading", { name: "Create account" })).toBeVisible();
  await expect(page.getByRole("button", { name: "Create account" })).toBeVisible();
  await expect(page.getByRole("heading", { name: "Log in" })).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Log in" })).toHaveCount(0);

  await expect(page.getByLabel("Name")).toBeVisible();
  await expect(page.getByLabel("PIN")).toBeVisible();
  await expect(page.locator("form input")).toHaveCount(2);
  await expect(page.getByText(/already have an account/i)).toBeVisible();

  await page.getByRole("link", { name: /log in/i }).click();

  await expect(page).toHaveURL(/\/login$/);
  await expect(page.getByRole("heading", { name: "Log in" })).toBeVisible();

  console.log("CODEVALID_TEST_ASSERTION_OK:api_59612528_3");
});
