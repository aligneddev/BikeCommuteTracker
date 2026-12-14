import { test, expect, useMock } from '../../helpers/codevalid-test.js';

async function loginAndOpenHistory(page) {
  await page.goto('/login');
  await page.getByLabel('Name').fill('Alex Rider');
  await page.getByLabel('PIN').fill('123456');
  await page.getByRole('button', { name: 'Log in' }).click();
  await expect(page).toHaveURL(/\/dashboard/);
  await page.goto('/rides/history');
  await expect(page.getByRole('table', { name: 'Ride history table' })).toBeVisible();
}

test('api_42404614_3: Only one row editable at a time', async ({ page }) => {
  await useMock('GET /api/rides/history', 'default');
  await useMock('GET /api/rides/gas-price', 'unavailable');

  await loginAndOpenHistory(page);

  const table = page.getByRole('table', { name: 'Ride history table' });
  const firstRow = table.locator('tbody tr').nth(0);
  const secondRow = table.locator('tbody tr').nth(1);

  await firstRow.getByRole('button', { name: 'Edit' }).click();
  await expect(firstRow.getByRole('button', { name: 'Save' })).toBeVisible();
  await expect(firstRow.getByRole('button', { name: 'Cancel' })).toBeVisible();

  const secondEditButton = secondRow.getByRole('button', { name: 'Edit' });
  if (await secondEditButton.isEnabled()) {
    await secondEditButton.click();
  }

  // First row must stay in edit mode and second row must not enter edit mode
  await expect(firstRow.getByRole('button', { name: 'Save' })).toBeVisible();
  await expect(secondRow.getByRole('button', { name: 'Save' })).toBeHidden();

  // After canceling the first row, the second row can enter edit mode
  await firstRow.getByRole('button', { name: 'Cancel' }).click();
  await expect(firstRow.getByRole('button', { name: 'Edit' })).toBeVisible();

  await secondRow.getByRole('button', { name: 'Edit' }).click();
  await expect(secondRow.getByRole('button', { name: 'Save' })).toBeVisible();

  console.log('CODEVALID_TEST_ASSERTION_OK:api_42404614_3');
});
