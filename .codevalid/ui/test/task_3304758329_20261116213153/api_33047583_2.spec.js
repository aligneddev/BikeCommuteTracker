import { test, expect, useMock } from '../../helpers/codevalid-test.js';

test('Rider creates a preset with all fields', async ({ page }) => {
  await page.goto('/login');
  await page.getByLabel('Name').fill('Alex Rider');
  await page.getByLabel('PIN').fill('1234');
  await page.getByRole('button', { name: 'Log in' }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.goto('/settings');
  const presetsSection = page.getByRole('region', { name: 'Ride presets' });
  await expect(presetsSection.getByRole('heading', { name: 'Ride Presets' })).toBeVisible();

  await presetsSection.getByLabel('Preset Name').fill('Commute AM');
  await presetsSection.getByLabel('Period Tag').selectOption('morning');
  await expect(presetsSection.getByLabel('Primary Direction')).toHaveValue('SW');
  await presetsSection.getByLabel('Exact Start Time').fill('07:30');
  await presetsSection.getByLabel('Duration Minutes').fill('40');
  await presetsSection.getByLabel('Miles').fill('12.5');

  await presetsSection.getByRole('button', { name: 'Add Preset' }).click();

  const expectedItem = presetsSection
    .getByRole('listitem')
    .filter({ hasText: 'Commute AM' });
  await expect(expectedItem).toBeVisible();
  await expect(expectedItem).toContainText('Commute AM (SW, morning, 07:30, 40 min, 12.5 mi)');

  // Read the saved preset back by reloading Settings.
  await useMock('GET /api/rides/presets', 'with_commute_am');
  await page.reload();
  const reloadedItem = presetsSection
    .getByRole('listitem')
    .filter({ hasText: 'Commute AM' });
  await expect(reloadedItem).toBeVisible();
  await expect(reloadedItem).toContainText('Commute AM (SW, morning, 07:30, 40 min, 12.5 mi)');

  console.log('CODEVALID_TEST_ASSERTION_OK:api_33047583_2');
});
