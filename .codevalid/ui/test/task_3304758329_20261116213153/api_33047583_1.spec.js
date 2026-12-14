import { test, expect } from '../../helpers/codevalid-test.js';

test('Username menu opens Settings by click or hover', async ({ page }) => {
  await page.goto('/login');
  await page.getByLabel('Name').fill('Alex Rider');
  await page.getByLabel('PIN').fill('1234');
  await page.getByRole('button', { name: 'Log in' }).click();
  await expect(page).toHaveURL(/\/dashboard$/);

  const userTrigger = page.getByRole('button', { name: 'Alex Rider' });
  const settingsLink = page.getByRole('link', { name: 'Settings' });
  const logoutButton = page.getByRole('button', { name: 'Log out' });

  // First interaction: open the username menu by clicking it and choose Settings.
  await userTrigger.click();
  await expect(settingsLink).toBeVisible();
  await expect(logoutButton).toBeVisible();
  await settingsLink.click();
  await expect(page).toHaveURL(/\/settings$/);
  await expect(page.getByRole('heading', { name: 'Settings', level: 1 })).toBeVisible();

  // Return to dashboard and move pointer away from the username menu so it closes.
  await page.getByRole('link', { name: 'Dashboard', exact: true }).click();
  await expect(page).toHaveURL(/\/dashboard$/);
  await expect(settingsLink).not.toBeVisible();

  // Second interaction: open the username menu by hovering over it and choose Settings.
  await userTrigger.hover();
  await expect(settingsLink).toBeVisible();
  await expect(logoutButton).toBeVisible();
  await settingsLink.click();
  await expect(page).toHaveURL(/\/settings$/);
  await expect(page.getByRole('heading', { name: 'Settings', level: 1 })).toBeVisible();

  console.log('CODEVALID_TEST_ASSERTION_OK:api_33047583_1');
});
