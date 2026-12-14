import { test, expect } from '../../helpers/codevalid-test.js';

test('Period suggests SW for morning and NE for afternoon', async ({ page }) => {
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

  await periodSelect.selectOption('afternoon');
  await expect(directionSelect).toHaveValue('NE');

  await periodSelect.selectOption('morning');
  await expect(directionSelect).toHaveValue('SW');

  console.log('CODEVALID_TEST_ASSERTION_OK:api_33047583_4');
});
