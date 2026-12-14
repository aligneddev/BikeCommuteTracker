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

test('api_42404614_8: Date with no price keeps the current gas price', async ({ page }) => {
  await useMock('GET /api/rides/history', 'default');
  await useMock('GET /api/rides/gas-price', 'unavailable');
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

  const gasLookupPromise = page.waitForResponse(
    (res) => res.url().includes('/api/rides/gas-price') && res.url().includes('2020-01-05')
  );
  await firstRow.getByLabel('Date', { exact: true }).fill('2020-01-05T08:30');
  await gasLookupPromise;

  // Gas price input retains its previous value when no price exists for the new date
  await expect(gasPriceInput).toHaveValue('3.4500');

  await useMock('GET /api/rides/history', 'after_date_no_price');
  await firstRow.getByRole('button', { name: 'Save' }).click();

  await expect(firstRow.getByRole('button', { name: 'Edit' })).toBeVisible();
  await expect(firstRow).toContainText('Jan 5, 2020');
  await expect(firstRow).toContainText('$3.4500');
  expect(savedPayload).toMatchObject({
    rideDateTimeLocal: '2020-01-05T08:30',
    gasPricePerGallon: 3.45,
  });

  console.log('CODEVALID_TEST_ASSERTION_OK:api_42404614_8');
});
