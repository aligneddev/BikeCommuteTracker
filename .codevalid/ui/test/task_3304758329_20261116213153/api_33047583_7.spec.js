import { test, expect, useMock } from '../../helpers/codevalid-test.js';

test('Missing or invalid miles block saving', async ({ page }) => {
  await useMock('GET /api/rides/presets', 'with_baseline');

  await page.goto('/login');
  await page.getByLabel('Name').fill('Alex Rider');
  await page.getByLabel('PIN').fill('1234');
  await page.getByRole('button', { name: 'Log in' }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  await page.goto('/settings');
  const presetsSection = page.getByRole('region', { name: 'Ride presets' });
  await expect(presetsSection.getByRole('heading', { name: 'Ride Presets' })).toBeVisible();

  const nameInput = presetsSection.getByLabel('Preset Name');
  const durationInput = presetsSection.getByLabel('Duration Minutes');
  const milesInput = presetsSection.getByLabel('Miles');
  const addButton = presetsSection.getByRole('button', { name: 'Add Preset' });
  const presetItems = presetsSection.getByRole('listitem');

  await expect(presetItems).toHaveCount(1);
  await expect(presetItems.first()).toContainText('Baseline Commute (SW, morning, 07:30, 30 min, 10 mi)');

  // 1. Empty miles
  await nameInput.fill('Empty Miles');
  await durationInput.fill('30');
  await milesInput.fill('');
  await addButton.click();
  await expect(page.getByRole('alert')).toContainText(/miles must be greater than 0/i);
  await expect(presetItems).toHaveCount(1);

  // 2. Zero miles
  await nameInput.fill('Zero Miles');
  await durationInput.fill('30');
  await milesInput.fill('0');
  await addButton.click();
  const zeroCheck = await milesInput.evaluate((el) => ({
    valid: el.validity.valid,
    message: el.validationMessage,
  }));
  expect(zeroCheck.valid).toBe(false);
  expect(zeroCheck.message).toMatch(/greater than or equal to 0\.01|greater than 0|positive/i);
  await expect(presetItems).toHaveCount(1);

  // 3. Negative miles
  await nameInput.fill('Negative Miles');
  await durationInput.fill('30');
  await milesInput.fill('-5');
  await addButton.click();
  const negativeCheck = await milesInput.evaluate((el) => ({
    valid: el.validity.valid,
    message: el.validationMessage,
  }));
  expect(negativeCheck.valid).toBe(false);
  expect(negativeCheck.message).toMatch(/greater than or equal to 0\.01|greater than 0|positive/i);
  await expect(presetItems).toHaveCount(1);

  // 4. Non-numeric text
  await nameInput.fill('Text Miles');
  await durationInput.fill('30');
  await milesInput.fill('');
  await milesInput.click();
  await milesInput.pressSequentially('invalid');
  await addButton.click();
  await expect(page.getByRole('alert')).toContainText(/miles must be greater than 0/i);

  // Existing preset remains unchanged and no invalid preset was stored.
  await expect(presetItems).toHaveCount(1);
  await expect(presetItems.first()).toContainText('Baseline Commute (SW, morning, 07:30, 30 min, 10 mi)');

  console.log('CODEVALID_TEST_ASSERTION_OK:api_33047583_7');
});
