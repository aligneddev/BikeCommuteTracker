import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("Duplicate name ignoring case and spaces is rejected", async ({ page }) => {
  // First signup creates 'Alex'
  await useMock("POST /api/users/signup", "default");
  await page.goto("/signup");
  await expect(page.getByRole("heading", { name: "Create account" })).toBeVisible();

  await page.getByLabel("Name").fill("Alex");
  await page.getByLabel("PIN").fill("482913");
  const firstResPromise = page.waitForResponse(
    (res) => res.url().includes("/api/users/signup") && res.request().method() === "POST",
  );
  await page.getByRole("button", { name: "Create account" }).click();
  expect((await firstResPromise).status()).toBe(201);
  await expect(page).toHaveURL(/\/login$/);

  // Second signup with '  alex ' is rejected with 'name already exists'
  await useMock("POST /api/users/signup", "duplicate_name");
  await page.goto("/signup");
  await expect(page.getByRole("heading", { name: "Create account" })).toBeVisible();

  await page.getByLabel("Name").fill("  alex ");
  await page.getByLabel("PIN").fill("482913");
  const secondResPromise = page.waitForResponse(
    (res) => res.url().includes("/api/users/signup") && res.request().method() === "POST",
  );
  await page.getByRole("button", { name: "Create account" }).click();
  expect((await secondResPromise).status()).toBe(409);

  await expect(page).toHaveURL(/\/signup$/);
  await expect(page.getByText(/name already exists/i)).toBeVisible();

  console.log("CODEVALID_TEST_ASSERTION_OK:api_59612528_9");
});
