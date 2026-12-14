import { test, expect, useMock } from '../../helpers/codevalid-test.js';

test('Duplicate preset name for the same rider is blocked', async ({ page }) => {
  await useMock('GET /api/rides/presets', 'commute_am_and_pm');
  await useMock('POST /api/rides/presets', 'duplicate_name');
  await useMock('PUT /api/rides/presets/:id', 'duplicate_name');

  await page.goto('/login');
  await page.getByLabel('Name').fill('Alex Rider');
  await page.getByLabel('PIN').fill('1234');
  await page.getByRole('button', { name: 'Log in' }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.goto('/settings');
  const presetsSection = page.getByRole('region', { name: 'Ride presets' });
  await expect(presetsSection.getByRole('heading', { name: 'Ride Presets' })).toBeVisible();

  const presetItems = presetsSection.getByRole('listitem');
  const commuteAmItem = presetItems.filter({ hasText: 'Commute AM' });
  const commutePmItem = presetItems.filter({ hasText: 'Commute PM' });
  await expect(presetItems).toHaveCount(2);
  await expect(commuteAmItem).toContainText('Commute AM (SW, morning, 07:30, 40 min, 12.5 mi)');
  await expect(commutePmItem).toContainText('Commute PM (NE, afternoon, 17:15, 42 min, 12.5 mi)');

  // 1. Try creating a new preset with duplicate name 'Commute AM'.
  await presetsSection.getByLabel('Preset Name').fill('Commute AM');
  await presetsSection.getByLabel('Exact Start Time').fill('08:00');
  await presetsSection.getByLabel('Duration Minutes').fill('30');
  await presetsSection.getByLabel('Miles').fill('9');
  await presetsSection.getByRole('button', { name: 'Add Preset' }).click();

  await expect(page.getByRole('alert')).toContainText(/already exists|unique/i);
  await expect(presetItems).toHaveCount(2);

  // 2. Try renaming 'Commute PM' to 'Commute AM'.
  await commutePmItem.getByRole('button', { name: 'Edit' }).click();
  await presetsSection.getByLabel('Preset Name').fill('Commute AM');
  await presetsSection.getByRole('button', { name: 'Save Preset' }).click();

  await expect(page.getByRole('alert')).toContainText(/already exists|unique/i);
  await expect(presetItems).toHaveCount(2);
  await expect(commuteAmItem).toContainText('Commute AM (SW, morning, 07:30, 40 min, 12.5 mi)');
  await expect(commutePmItem).toContainText('Commute PM (NE, afternoon, 17:15, 42 min, 12.5 mi)');

  console.log('CODEVALID_TEST_ASSERTION_OK:api_33047583_8');
});
