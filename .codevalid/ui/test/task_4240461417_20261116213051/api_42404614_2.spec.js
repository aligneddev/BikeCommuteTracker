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

test('api_42404614_2: Cancel restores original values', async ({ page }) => {
  await useMock('GET /api/rides/history', 'default');
  await useMock('GET /api/rides/gas-price', 'unavailable');

  const putRequests = [];
  page.on('request', (req) => {
    if (req.method() === 'PUT' && req.url().includes('/api/rides/')) {
      putRequests.push(req.url());
    }
  });

  await loginAndOpenHistory(page);

  const table = page.getByRole('table', { name: 'Ride history table' });
  const firstRow = table.locator('tbody tr').first();

  await expect(firstRow).toContainText('Mar 20, 2026');
  await expect(firstRow).toContainText('10.5 mi');
  await expect(firstRow).toContainText('62°F');
  await expect(firstRow).toContainText('$3.4500');
  await expect(firstRow).toContainText('North');

  await firstRow.getByRole('button', { name: 'Edit' }).click();
  await expect(firstRow.getByRole('button', { name: 'Save' })).toBeVisible();

  await firstRow.getByLabel('Miles', { exact: true }).fill('25.5');
  await firstRow.getByLabel('Temperature', { exact: true }).fill('78');
  await firstRow.getByLabel('Gas Price', { exact: true }).fill('4.2500');
  await firstRow.getByLabel('Direction', { exact: true }).selectOption('East');
  await firstRow.getByLabel('Difficulty', { exact: true }).selectOption('5');
  await firstRow.getByLabel('Notes', { exact: true }).fill('Unsaved edited note');

  await firstRow.getByRole('button', { name: 'Cancel' }).click();

  await expect(firstRow.getByRole('button', { name: 'Edit' })).toBeVisible();
  await expect(firstRow.getByRole('button', { name: 'Save' })).toBeHidden();
  await expect(firstRow).toContainText('Mar 20, 2026');
  await expect(firstRow).toContainText('10.5 mi');
  await expect(firstRow).toContainText('62°F');
  await expect(firstRow).toContainText('$3.4500');
  await expect(firstRow).toContainText('North');

  await firstRow.getByRole('button', { name: 'View ride note' }).click();
  await expect(firstRow.getByRole('tooltip')).toHaveText('Morning commute');
  expect(putRequests).toHaveLength(0);

  console.log('CODEVALID_TEST_ASSERTION_OK:api_42404614_2');
});
