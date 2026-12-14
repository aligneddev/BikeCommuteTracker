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

test('api_42404614_1: Rider edits and saves own ride', async ({ page }) => {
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

  await firstRow.getByRole('button', { name: 'Edit' }).click();
  await expect(firstRow.getByRole('button', { name: 'Save' })).toBeVisible();

  await firstRow.getByLabel('Date', { exact: true }).fill('2026-03-22T09:15');
  await firstRow.getByLabel('Miles', { exact: true }).fill('15.5');
  await firstRow.getByLabel('Temperature', { exact: true }).fill('72');
  await firstRow.getByLabel('Wind Speed', { exact: true }).fill('12');
  await firstRow.getByLabel('Wind Direction', { exact: true }).fill('90');
  await firstRow.getByLabel('Relative Humidity', { exact: true }).fill('60');
  await firstRow.getByLabel('Cloud Cover', { exact: true }).fill('35');
  await firstRow.getByLabel('Precipitation Type', { exact: true }).fill('Rain');
  await firstRow.getByLabel('Gas Price', { exact: true }).fill('3.8900');
  await firstRow.getByLabel('Direction', { exact: true }).selectOption('East');
  await firstRow.getByLabel('Difficulty', { exact: true }).selectOption('4');
  await firstRow.getByLabel('Notes', { exact: true }).fill('Updated scenic route');

  await useMock('GET /api/rides/history', 'after_edit');
  await firstRow.getByRole('button', { name: 'Save' }).click();

  await expect(firstRow.getByRole('button', { name: 'Edit' })).toBeVisible();
  await expect(firstRow).toContainText('Mar 22, 2026');
  await expect(firstRow).toContainText('15.5 mi');
  await expect(firstRow).toContainText('72°F');
  await expect(firstRow).toContainText('$3.8900');
  await expect(firstRow).toContainText('East');
  await expect(firstRow).toContainText('4');

  await firstRow.getByRole('button', { name: 'View ride note' }).click();
  await expect(firstRow.getByRole('tooltip')).toHaveText('Updated scenic route');

  expect(savedPayload).toMatchObject({
    rideDateTimeLocal: '2026-03-22T09:15',
    miles: 15.5,
    temperature: 72,
    gasPricePerGallon: 3.89,
    windSpeedMph: 12,
    windDirectionDeg: 90,
    relativeHumidityPercent: 60,
    cloudCoverPercent: 35,
    precipitationType: 'Rain',
    primaryTravelDirection: 'East',
    difficulty: 4,
    note: 'Updated scenic route',
  });

  // Summary cards and visible filtered total reflect the updated ride (15.5 + 8.0 = 23.5 mi)
  await expect(page.getByRole('article', { name: 'This Month summary' })).toContainText('23.5 mi');
  await expect(page.getByRole('article', { name: 'This Year summary' })).toContainText('23.5 mi');
  await expect(page.getByRole('article', { name: 'All Time summary' })).toContainText('23.5 mi');
  await expect(page.getByLabel('Visible total miles')).toContainText('23.5 mi');

  // Confirmation message must appear after saving
  await expect(
    page.getByText(/ride updated|saved successfully|changes saved/i)
  ).toBeVisible({ timeout: 3000 });

  console.log('CODEVALID_TEST_ASSERTION_OK:api_42404614_1');
});
