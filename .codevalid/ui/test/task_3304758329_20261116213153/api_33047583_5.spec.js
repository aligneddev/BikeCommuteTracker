import { test, expect, useMock } from '../../helpers/codevalid-test.js';

test('Rider overrides the suggested direction', async ({ page }) => {
  await useMock('POST /api/rides/presets', 'morning_north');

  await page.goto('/login');
  await page.getByLabel('Name').fill('Alex Rider');
  await page.getByLabel('PIN').fill('1234');
  await page.getByRole('button', { name: 'Log in' }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.goto('/settings');
  const presetsSection = page.getByRole('region', { name: 'Ride presets' });
  await expect(presetsSection.getByRole('heading', { name: 'Ride Presets' })).toBeVisible();

  const periodSelect = presetsSection.getByLabel('Period Tag');
  const directionSelect = presetsSection.getByLabel('Primary Direction');

  await periodSelect.selectOption('morning');
  await expect(directionSelect).toHaveValue('SW');

  // Override suggested SW direction to North (N).
  await directionSelect.selectOption('North');
  await expect(directionSelect).toHaveValue('North');

  await presetsSection.getByLabel('Preset Name').fill('Custom Morning');
  await presetsSection.getByLabel('Exact Start Time').fill('08:00');
  await presetsSection.getByLabel('Duration Minutes').fill('35');
  await presetsSection.getByLabel('Miles').fill('12');
  await presetsSection.getByRole('button', { name: 'Add Preset' }).click();

  const savedItem = presetsSection
    .getByRole('listitem')
    .filter({ hasText: 'Custom Morning' });
  await expect(savedItem).toBeVisible();
  await expect(savedItem).toContainText('Custom Morning (North, morning, 08:00, 35 min, 12 mi)');

  await useMock('GET /api/rides/presets', 'with_morning_north');
  await page.reload();
  await expect(savedItem).toContainText('Custom Morning (North, morning, 08:00, 35 min, 12 mi)');

  console.log('CODEVALID_TEST_ASSERTION_OK:api_33047583_5');
});
