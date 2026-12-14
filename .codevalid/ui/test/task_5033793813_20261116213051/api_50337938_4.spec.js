import { test, expect, useMock } from '../../helpers/codevalid-test.js';

test('No milestone card while savings stay below the threshold', async ({ page }) => {
  await useMock('GET /api/dashboard/advanced', 'below_milestone');

  await page.goto('/login');
  await page.getByLabel('Name').fill('Commuter');
  await page.getByLabel('PIN').fill('1234');
  await page.getByRole('button', { name: 'Log in' }).click();

  const nav = page.getByRole('navigation', { name: 'Main navigation' });
  await expect(nav).toBeVisible();

  await nav.getByRole('link', { name: 'Advanced Stats' }).click();
  await expect(page.getByRole('heading', { name: 'Deep-dive into your savings.' })).toBeVisible();

  const savingsSection = page.getByRole('region', { name: 'Savings breakdown by time window' });
  await expect(savingsSection).toBeVisible();
  const allTimeRow = savingsSection.getByRole('row').filter({ hasText: 'All Time' });
  await expect(allTimeRow).toContainText('$1.40');

  const suggestionsSection = page.getByRole('region', { name: 'Personalized suggestions' });
  await expect(suggestionsSection).toBeVisible();
  await expect(suggestionsSection.getByRole('heading', { name: 'Suggestions' })).toBeVisible();
  await expect(suggestionsSection.getByText('Savings Milestone')).toHaveCount(0);
  await expect(
    suggestionsSection.getByRole('listitem').filter({ hasText: /milestone/i })
  ).toHaveCount(0);

  console.log('CODEVALID_TEST_ASSERTION_OK:api_50337938_4');
});
