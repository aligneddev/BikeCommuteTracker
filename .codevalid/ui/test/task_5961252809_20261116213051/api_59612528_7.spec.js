import { test, expect } from "../../helpers/codevalid-test.js";

test("Whitespace-only PIN is rejected", async ({ page }) => {
  let signupRequests = 0;
  page.on("request", (req) => {
    if (req.url().includes("/api/users/signup") && req.method() === "POST") {
      signupRequests += 1;
    }
  });

  await page.goto("/signup");
  await expect(page.getByRole("heading", { name: "Create account" })).toBeVisible();

  await page.getByLabel("Name").fill("Valid Rider");
  await page.getByLabel("PIN").fill("    ");
  await page.getByRole("button", { name: "Create account" }).click();

  await expect(page).toHaveURL(/\/signup$/);
  await expect(page.getByText("PIN must be numeric and 4 to 8 digits long.")).toBeVisible();
  await expect(page.getByText("Name is required.")).toHaveCount(0);
  expect(signupRequests).toBe(0);

  console.log("CODEVALID_TEST_ASSERTION_OK:api_59612528_7");
});
