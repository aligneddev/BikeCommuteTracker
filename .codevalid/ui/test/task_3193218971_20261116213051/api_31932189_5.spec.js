import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("api_31932189_5: Note over 500 characters is rejected", async ({
  page,
}) => {
  const overLimitNote = "x".repeat(501);

  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("GET /api/expenses", "single_editable");
  await useMock("PUT /api/expenses/:id", "note_too_long");

  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard/);

  await page.goto("/expenses/history");

  const table = page.getByRole("table", { name: "Expense history table" });
  await expect(table).toBeVisible();

  const row = table.locator("tbody tr").first();
  await expect(row).toContainText("Original brake cable note");

  await row.getByRole("button", { name: "Edit expense" }).click();
  const editNotes = row.getByLabel("Edit notes");
  await expect(editNotes).toBeVisible();
  await editNotes.fill(overLimitNote);

  await row.getByRole("button", { name: "Save" }).click();

  await expect(page.getByRole("alert")).toContainText("500");

  // Cancel edit and verify the stored expense retains its previous note
  await row.getByRole("button", { name: "Cancel" }).click();
  await expect(row).toContainText("Original brake cable note");

  console.log("CODEVALID_TEST_ASSERTION_OK:api_31932189_5");
});
