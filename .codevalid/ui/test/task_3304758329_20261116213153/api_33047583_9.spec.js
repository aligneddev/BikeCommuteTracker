import { test, expect, useMock } from '../../helpers/codevalid-test.js';

test('Different riders may use the same preset name', async ({ page }) => {
  // Rider A signs in and creates preset 'Commute AM'.
  await useMock('POST /api/users/identify', 'rider_a');
  await useMock('GET /api/rides/presets', 'default');
  await useMock('POST /api/rides/presets', 'rider_a_commute_am');

  await page.goto('/login');
  await page.getByLabel('Name').fill('Rider A');
  await page.getByLabel('PIN').fill('1111');
  await page.getByRole('button', { name: 'Log in' }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.goto('/settings');
  const presetsSection = page.getByRole('region', { name: 'Ride presets' });
  await expect(presetsSection.getByRole('heading', { name: 'Ride Presets' })).toBeVisible();

  await presetsSection.getByLabel('Preset Name').fill('Commute AM');
  await presetsSection.getByLabel('Period Tag').selectOption('morning');
  await presetsSection.getByLabel('Exact Start Time').fill('07:30');
  await presetsSection.getByLabel('Duration Minutes').fill('35');
  await presetsSection.getByLabel('Miles').fill('11.5');
  await presetsSection.getByRole('button', { name: 'Add Preset' }).click();

  await expect(
    presetsSection.getByRole('listitem').filter({ hasText: 'Commute AM' })
  ).toContainText('Commute AM (SW, morning, 07:30, 35 min, 11.5 mi)');

  // Rider A logs out via the username menu.
  await page.getByRole('button', { name: 'Rider A' }).hover();
  await page.getByRole('button', { name: 'Log out' }).click();
  await expect(page).toHaveURL(/\/login$/);

  // Rider B signs in and creates their own preset named 'Commute AM'.
  await useMock('POST /api/users/identify', 'rider_b');
  await useMock('GET /api/rides/presets', 'default');
  await useMock('POST /api/rides/presets', 'rider_b_commute_am');

  await page.getByLabel('Name').fill('Rider B');
  await page.getByLabel('PIN').fill('2222');
  await page.getByRole('button', { name: 'Log in' }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.goto('/settings');
  await expect(presetsSection.getByRole('heading', { name: 'Ride Presets' })).toBeVisible();
  await expect(presetsSection.getByRole('listitem')).toHaveCount(0);

  await presetsSection.getByLabel('Preset Name').fill('Commute AM');
  await presetsSection.getByLabel('Period Tag').selectOption('morning');
  await presetsSection.getByLabel('Exact Start Time').fill('08:15');
  await presetsSection.getByLabel('Duration Minutes').fill('25');
  await presetsSection.getByLabel('Miles').fill('8.5');
  await presetsSection.getByRole('button', { name: 'Add Preset' }).click();

  await expect(page.getByText('Preset created.')).toBeVisible();
  const riderBItem = presetsSection.getByRole('listitem').filter({ hasText: 'Commute AM' });
  await expect(riderBItem).toBeVisible();
  await expect(riderBItem).toContainText('Commute AM (SW, morning, 08:15, 25 min, 8.5 mi)');

  console.log('CODEVALID_TEST_ASSERTION_OK:api_33047583_9');
});
