import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("PIN length boundaries are enforced", async ({ page }) => {
  await useMock("POST /api/users/signup", "default");
  await page.goto("/signup");
  await expect(page.getByRole("heading", { name: "Create account" })).toBeVisible();

  // 3-digit PIN is rejected
  await page.getByLabel("Name").fill("Short Pin Rider");
  await page.getByLabel("PIN").fill("123");
  await page.getByRole("button", { name: "Create account" }).click();

  await expect(page).toHaveURL(/\/signup$/);
  await expect(page.getByText("PIN must be numeric and 4 to 8 digits long.")).toBeVisible();

  // 9-digit PIN is rejected
  await page.getByLabel("Name").fill("Long Pin Rider");
  await page.getByLabel("PIN").fill("123456789");
  await page.getByRole("button", { name: "Create account" }).click();

  await expect(page).toHaveURL(/\/signup$/);
  await expect(page.getByText("PIN must be numeric and 4 to 8 digits long.")).toBeVisible();

  // 4-digit PIN succeeds
  await page.getByLabel("Name").fill("Four Digit Rider");
  await page.getByLabel("PIN").fill("1234");
  const res4Promise = page.waitForResponse(
    (res) => res.url().includes("/api/users/signup") && res.request().method() === "POST",
  );
  await page.getByRole("button", { name: "Create account" }).click();
  expect((await res4Promise).status()).toBe(201);

  await expect(page).toHaveURL(/\/login$/);
  await expect(page.getByLabel("Name")).toHaveValue("Four Digit Rider");

  // 8-digit PIN succeeds
  await page.goto("/signup");
  await expect(page.getByRole("heading", { name: "Create account" })).toBeVisible();
  await page.getByLabel("Name").fill("Eight Digit Rider");
  await page.getByLabel("PIN").fill("12345678");
  const res8Promise = page.waitForResponse(
    (res) => res.url().includes("/api/users/signup") && res.request().method() === "POST",
  );
  await page.getByRole("button", { name: "Create account" }).click();
  expect((await res8Promise).status()).toBe(201);

  await expect(page).toHaveURL(/\/login$/);
  await expect(page.getByLabel("Name")).toHaveValue("Eight Digit Rider");

  console.log("CODEVALID_TEST_ASSERTION_OK:api_59612528_6");
});
