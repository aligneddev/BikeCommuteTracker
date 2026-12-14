import { test, expect, useMock } from '../../helpers/codevalid-test.js';

test('Rider updates and removes own preset', async ({ page }) => {
  await useMock('GET /api/rides/presets', 'two_presets');

  await page.goto('/login');
  await page.getByLabel('Name').fill('Alex Rider');
  await page.getByLabel('PIN').fill('1234');
  await page.getByRole('button', { name: 'Log in' }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.goto('/settings');
  const presetsSection = page.getByRole('region', { name: 'Ride presets' });
  await expect(presetsSection.getByRole('heading', { name: 'Ride Presets' })).toBeVisible();

  const morningItem = presetsSection
    .getByRole('listitem')
    .filter({ hasText: 'Morning Commute' });
  const eveningItem = presetsSection
    .getByRole('listitem')
    .filter({ hasText: 'Evening Commute' });

  await expect(morningItem).toContainText('Morning Commute (SW, morning, 07:00, 30 min, 10 mi)');
  await expect(eveningItem).toContainText('Evening Commute (NE, afternoon, 17:30, 45 min, 12.5 mi)');

  // Edit miles and start time of Morning Commute.
  await morningItem.getByRole('button', { name: 'Edit' }).click();
  await presetsSection.getByLabel('Exact Start Time').fill('07:45');
  await presetsSection.getByLabel('Miles').fill('15');
  await presetsSection.getByRole('button', { name: 'Save Preset' }).click();

  await expect(morningItem).toContainText('Morning Commute (SW, morning, 07:45, 30 min, 15 mi)');

  // Remove Evening Commute.
  await eveningItem.getByRole('button', { name: 'Delete' }).click();
  await expect(eveningItem).toHaveCount(0);
  await expect(morningItem).toBeVisible();

  // Verify persisted state on reload.
  await useMock('GET /api/rides/presets', 'after_update_and_delete');
  await page.reload();
  await expect(morningItem).toContainText('Morning Commute (SW, morning, 07:45, 30 min, 15 mi)');
  await expect(eveningItem).toHaveCount(0);

  console.log('CODEVALID_TEST_ASSERTION_OK:api_33047583_3');
});
