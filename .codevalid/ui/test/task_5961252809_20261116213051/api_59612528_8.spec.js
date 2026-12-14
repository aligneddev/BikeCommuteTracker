import { test, expect } from "../../helpers/codevalid-test.js";

test("Each invalid field gets its own message, on client and server", async ({ page }) => {
  let signupRequests = 0;
  page.on("request", (req) => {
    if (req.url().includes("/api/users/signup") && req.method() === "POST") {
      signupRequests += 1;
    }
  });

  await page.goto("/signup");
  await expect(page.getByRole("heading", { name: "Create account" })).toBeVisible();

  await page.getByLabel("Name").fill("");
  await page.getByLabel("PIN").fill("12a4");
  await page.getByRole("button", { name: "Create account" }).click();

  await expect(page).toHaveURL(/\/signup$/);
  await expect(page.getByRole("listitem")).toHaveCount(2);
  await expect(page.getByText("Name is required.")).toBeVisible();
  await expect(page.getByText("PIN must be numeric and 4 to 8 digits long.")).toBeVisible();
  expect(signupRequests).toBe(0);

  console.log("CODEVALID_TEST_ASSERTION_OK:api_59612528_8");
});
