import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("Valid signup creates one rider profile", async ({ page }) => {
  const riderName = "Alex Commuter";
  const riderPin = "482913";

  await useMock("POST /api/users/signup", "default");
  await page.goto("/signup");

  await expect(page.getByRole("heading", { name: "Create account" })).toBeVisible();

  await page.getByLabel("Name").fill(riderName);
  await page.getByLabel("PIN").fill(riderPin);

  const responsePromise = page.waitForResponse(
    (res) => res.url().includes("/api/users/signup") && res.request().method() === "POST",
  );
  await page.getByRole("button", { name: "Create account" }).click();
  const response = await responsePromise;

  expect(response.status()).toBe(201);
  const body = await response.json();
  expect(body.userId).toBeGreaterThan(0);

  await expect(page).toHaveURL(/\/login$/);
  await expect(page.getByRole("heading", { name: "Log in" })).toBeVisible();
  await expect(page.getByLabel("Name")).toHaveValue(riderName);
  await expect(page.getByRole("listitem")).toHaveCount(0);

  console.log("CODEVALID_TEST_ASSERTION_OK:api_59612528_1");
});
