import { test, expect, useMock } from "../../helpers/codevalid-test.js";

test("api_31932189_4: Long note truncated in list, full in edit mode", async ({
  page,
}) => {
  const fullNote = `LONG_NOTE_START ${"a".repeat(469)} LONG_NOTE_END!`;

  await useMock("GET /health", "default");
  await useMock("POST /api/users/identify", "default");
  await useMock("GET /api/dashboard", "default");
  await useMock("GET /api/expenses", "long_note_500");

  await page.goto("/login");
  await page.getByLabel("Name").fill("Alex Rider");
  await page.getByLabel("PIN").fill("1234");
  await page.getByRole("button", { name: "Log in" }).click();
  await expect(page).toHaveURL(/\/dashboard/);

  await page.goto("/expenses/history");

  const table = page.getByRole("table", { name: "Expense history table" });
  await expect(table).toBeVisible();

  const row = table.locator("tbody tr").first();
  const notesCell = row.getByRole("cell").nth(2);
  await expect(notesCell).toContainText("LONG_NOTE_START");

  // List must show a truncated preview (either text shorter than 500 chars or CSS overflow truncation)
  const isTruncatedInList = await notesCell.evaluate((el) => {
    const text = (el.textContent || "").trim();
    if (text.length < 500) {
      return true;
    }
    const style = window.getComputedStyle(el);
    const clips =
      style.overflow !== "visible" ||
      style.overflowX !== "visible" ||
      style.overflowY !== "visible" ||
      style.textOverflow === "ellipsis" ||
      style.webkitLineClamp !== "none";
    return clips && (el.scrollWidth > el.clientWidth || el.scrollHeight > el.clientHeight);
  });
  expect(isTruncatedInList).toBe(true);

  // Opening edit mode shows all 500 characters unchanged
  await row.getByRole("button", { name: "Edit expense" }).click();
  const editNotes = row.getByLabel("Edit notes");
  await expect(editNotes).toBeVisible();
  await expect(editNotes).toHaveValue(fullNote);

  console.log("CODEVALID_TEST_ASSERTION_OK:api_31932189_4");
});
