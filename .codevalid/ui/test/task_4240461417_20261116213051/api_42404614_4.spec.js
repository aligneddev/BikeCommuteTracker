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

test('api_42404614_4: Missing required field or non-positive miles blocks save', async ({ page }) => {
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

  await firstRow.getByRole('button', { name: 'Edit' }).click();
  const milesInput = firstRow.getByLabel('Miles', { exact: true });
  await expect(milesInput).toBeVisible();

  // Zero miles blocks save
  await milesInput.fill('0');
  await firstRow.getByRole('button', { name: 'Save' }).click();
  await expect(page.getByRole('alert')).toContainText(/miles must be greater than 0/i);
  await expect(milesInput).toHaveValue('0');
  await expect(firstRow.getByRole('button', { name: 'Cancel' })).toBeVisible();

  // Negative miles blocks save
  await milesInput.fill('-5');
  await firstRow.getByRole('button', { name: 'Save' }).click();
  await expect(page.getByRole('alert')).toContainText(/miles must be greater than 0/i);
  await expect(milesInput).toHaveValue('-5');
  await expect(firstRow.getByRole('button', { name: 'Cancel' })).toBeVisible();

  // Cleared required miles field blocks save
  await milesInput.fill('');
  await firstRow.getByRole('button', { name: 'Save' }).click();
  await expect(page.getByRole('alert')).toContainText(/miles must be greater than 0/i);
  await expect(milesInput).toHaveValue('');
  await expect(firstRow.getByRole('button', { name: 'Cancel' })).toBeVisible();

  expect(putRequests).toHaveLength(0);

  // Cancel confirms stored ride remains unchanged
  await firstRow.getByRole('button', { name: 'Cancel' }).click();
  await expect(firstRow).toContainText('10.5 mi');

  console.log('CODEVALID_TEST_ASSERTION_OK:api_42404614_4');
});
