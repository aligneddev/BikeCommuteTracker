import { test, expect, useMock } from '../../helpers/codevalid-test.js';

test.use({ serviceWorkers: 'block' });

test('Partial profile saves and keeps blank fields unset', async ({ page }) => {
  await useMock('POST /api/users/identify', 'default');
  await useMock('GET /api/users/me/settings', 'default');
  await useMock('PUT /api/users/me/settings', 'partial_mileage_only');

  await page.goto('/login');
  await page.getByLabel('Name').fill('Rider One');
  await page.getByLabel('PIN').fill('123456');
  await page.getByRole('button', { name: 'Log in' }).click();
  await expect(page).toHaveURL(/\/dashboard/);

  await page.goto('/settings');
  await expect(page.getByRole('heading', { name: 'Settings', level: 1 })).toBeVisible();

  await page.getByLabel('Mileage Rate (cents per mile)').fill('62.5');

  const saveRequestPromise = page.waitForRequest(
    (req) => req.url().includes('/api/users/me/settings') && req.method() === 'PUT',
  );
  await page.getByRole('button', { name: 'Save Settings' }).click();
  const saveRequest = await saveRequestPromise;
  expect(saveRequest.postDataJSON()).toEqual({ mileageRateCents: 62.5 });

  await expect(page.getByText('Settings saved successfully.')).toBeVisible();

  await useMock('GET /api/users/me/settings', 'partial_mileage_only');
  await page.reload();
  await expect(page.getByRole('heading', { name: 'Settings', level: 1 })).toBeVisible();

  await expect(page.getByLabel('Mileage Rate (cents per mile)')).toHaveValue('62.5');
  await expect(page.getByLabel('Average Car MPG')).toHaveValue('');
  await expect(page.getByLabel('Yearly Goal')).toHaveValue('');
  await expect(page.getByLabel('Oil Change Price')).toHaveValue('');
  await expect(page.getByLabel('EIA Gas Price API Key')).toHaveValue('');
  await expect(page.getByLabel('Open-Meteo API Key (optional)')).toHaveValue('');
  await expect(page.getByLabel('Gas Grade')).toHaveValue('Regular');

  console.log('CODEVALID_TEST_ASSERTION_OK:api_47116433_3');
});
