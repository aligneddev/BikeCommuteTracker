import { test, expect, useMock } from '../../helpers/codevalid-test.js';

test('Rider saves and reloads full settings', async ({ page }) => {
  await useMock('POST /api/users/identify', 'default');
  await useMock('GET /api/users/me/settings', 'default');
  await useMock('PUT /api/users/me/settings', 'full_saved');

  await page.goto('/login');
  await page.getByLabel('Name').fill('Rider One');
  await page.getByLabel('PIN').fill('123456');
  await page.getByRole('button', { name: 'Log in' }).click();
  await expect(page).toHaveURL(/\/dashboard/);

  await page.goto('/settings');
  await expect(page.getByRole('heading', { name: 'Settings', level: 1 })).toBeVisible();

  await page.getByLabel('Average Car MPG').fill('31.5');
  await page.getByLabel('Yearly Goal').fill('1800');
  await page.getByLabel('Oil Change Price').fill('89.99');
  await page.getByLabel('Mileage Rate (cents per mile)').fill('67.25');
  await page.getByLabel('Gas Grade').selectOption('Premium');
  await page.getByLabel('Location', { exact: true }).fill('Downtown Office');
  await page.getByLabel('Latitude').fill('42.3601');
  await page.getByLabel('Longitude').fill('-71.0589');
  await page.getByLabel('EIA Gas Price API Key').fill('eia-key-123');
  await page.getByLabel('Open-Meteo API Key (optional)').fill('weather-key-456');

  const saveRequestPromise = page.waitForRequest(
    (req) => req.url().includes('/api/users/me/settings') && req.method() === 'PUT',
  );
  await page.getByRole('button', { name: 'Save Settings' }).click();
  const saveRequest = await saveRequestPromise;
  const sentPayload = saveRequest.postDataJSON();
  expect(sentPayload.averageCarMpg).toBe(31.5);
  expect(sentPayload.yearlyGoalMiles).toBe(1800);
  expect(sentPayload.oilChangePrice).toBe(89.99);
  expect(sentPayload.mileageRateCents).toBe(67.25);
  expect(sentPayload.gasGrade).toBe('Premium');
  expect(sentPayload.locationLabel).toBe('Downtown Office');
  expect(sentPayload.latitude).toBe(42.3601);
  expect(sentPayload.longitude).toBe(-71.0589);
  expect(sentPayload.eiaGasApiKey).toBe('eia-key-123');
  expect(sentPayload.weatherApiKey).toBe('weather-key-456');

  await expect(page.getByText('Settings saved successfully.')).toBeVisible();

  await useMock('GET /api/users/me/settings', 'full_saved');
  await page.reload();
  await expect(page.getByRole('heading', { name: 'Settings', level: 1 })).toBeVisible();

  await expect(page.getByLabel('Average Car MPG')).toHaveValue('31.5');
  await expect(page.getByLabel('Yearly Goal')).toHaveValue('1800');
  await expect(page.getByLabel('Oil Change Price')).toHaveValue('89.99');
  await expect(page.getByLabel('Mileage Rate (cents per mile)')).toHaveValue('67.25');
  await expect(page.getByLabel('Gas Grade')).toHaveValue('Premium');
  await expect(page.getByLabel('Location', { exact: true })).toHaveValue('Downtown Office');
  await expect(page.getByLabel('Latitude')).toHaveValue('42.3601');
  await expect(page.getByLabel('Longitude')).toHaveValue('-71.0589');
  await expect(page.getByLabel('EIA Gas Price API Key')).toHaveValue('eia-key-123');
  await expect(page.getByLabel('Open-Meteo API Key (optional)')).toHaveValue('weather-key-456');

  console.log('CODEVALID_TEST_ASSERTION_OK:api_47116433_1');
});
