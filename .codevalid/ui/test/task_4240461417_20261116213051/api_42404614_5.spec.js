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

test('api_42404614_5: Invalid gas price blocks save, blank is accepted', async ({ page }) => {
  await useMock('GET /api/rides/history', 'default');
  await useMock('GET /api/rides/gas-price', 'unavailable');
  await useMock('PUT /api/rides/:rideId', 'default');

  const putPayloads = [];
  page.on('request', (req) => {
    if (req.method() === 'PUT' && req.url().includes('/api/rides/101')) {
      putPayloads.push(req.postDataJSON());
    }
  });

  await loginAndOpenHistory(page);

  const table = page.getByRole('table', { name: 'Ride history table' });
  const firstRow = table.locator('tbody tr').first();

  await expect(firstRow).toContainText('$3.4500');
  await firstRow.getByRole('button', { name: 'Edit' }).click();

  const gasPriceInput = firstRow.getByLabel('Gas Price', { exact: true });
  await expect(gasPriceInput).toHaveValue('3.4500');

  // Negative gas price blocks save
  await gasPriceInput.fill('-1.5');
  await firstRow.getByRole('button', { name: 'Save' }).click();

  await expect(page.getByRole('alert')).toContainText(/gas price/i);
  await expect(gasPriceInput).toHaveValue('-1.5');
  await expect(firstRow.getByRole('button', { name: 'Cancel' })).toBeVisible();
  expect(putPayloads).toHaveLength(0);

  // Clearing gas price allows saving and stores it as absent
  await gasPriceInput.fill('');
  await useMock('GET /api/rides/history', 'after_clear_gas_price');
  await firstRow.getByRole('button', { name: 'Save' }).click();

  await expect(firstRow.getByRole('button', { name: 'Edit' })).toBeVisible();
  await expect(firstRow).not.toContainText('$3.4500');
  await expect(firstRow).toContainText('N/A');
  expect(putPayloads).toHaveLength(1);
  expect(putPayloads[0].gasPricePerGallon).toBeUndefined();

  console.log('CODEVALID_TEST_ASSERTION_OK:api_42404614_5');
});
