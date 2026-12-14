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

test('api_42404614_7: Date change refreshes gas price using current grade', async ({ page }) => {
  await useMock('GET /api/rides/history', 'default');
  await useMock('GET /api/rides/gas-price', 'default');
  await useMock('PUT /api/rides/:rideId', 'default');

  let savedPayload = null;
  page.on('request', (req) => {
    if (req.method() === 'PUT' && req.url().includes('/api/rides/101')) {
      savedPayload = req.postDataJSON();
    }
  });

  await loginAndOpenHistory(page);

  const table = page.getByRole('table', { name: 'Ride history table' });
  const firstRow = table.locator('tbody tr').first();

  await expect(firstRow).toContainText('$3.4500');
  await firstRow.getByRole('button', { name: 'Edit' }).click();

  const gasPriceInput = firstRow.getByLabel('Gas Price', { exact: true });
  await expect(gasPriceInput).toHaveValue('3.4500');

  await useMock('GET /api/rides/gas-price', 'premium_new_date');

  const gasLookupPromise = page.waitForResponse(
    (res) => res.url().includes('/api/rides/gas-price') && res.url().includes('2026-02-15')
  );
  await firstRow.getByLabel('Date', { exact: true }).fill('2026-02-15T08:30');
  await gasLookupPromise;

  await expect(gasPriceInput).toHaveValue('4.189');

  await useMock('GET /api/rides/history', 'after_gas_price_refresh');
  await firstRow.getByRole('button', { name: 'Save' }).click();

  await expect(firstRow.getByRole('button', { name: 'Edit' })).toBeVisible();
  await expect(firstRow).toContainText('Feb 15, 2026');
  await expect(firstRow).toContainText('$4.1890');
  expect(savedPayload).toMatchObject({
    rideDateTimeLocal: '2026-02-15T08:30',
    gasPricePerGallon: 4.189,
  });

  console.log('CODEVALID_TEST_ASSERTION_OK:api_42404614_7');
});
