import { test, expect, useMock } from '../../helpers/codevalid-test.js';

test('No consistency card when rider has not ridden this week', async ({ page }) => {
  await useMock('GET /api/dashboard/advanced', 'no_rides_this_week');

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
  await expect(savingsSection.getByRole('row').filter({ hasText: 'This Week' })).toContainText('0.0 mi');
  await expect(savingsSection.getByRole('row').filter({ hasText: 'All Time' })).toContainText('10.0 mi');

  const suggestionsSection = page.getByRole('region', { name: 'Personalized suggestions' });
  await expect(suggestionsSection).toBeVisible();
  await expect(suggestionsSection.getByRole('heading', { name: 'Suggestions' })).toBeVisible();
  await expect(suggestionsSection.getByText('Great Consistency!')).toHaveCount(0);
  await expect(
    suggestionsSection.getByRole('listitem').filter({ hasText: /consistency/i })
  ).toHaveCount(0);

  console.log('CODEVALID_TEST_ASSERTION_OK:api_50337938_2');
});
