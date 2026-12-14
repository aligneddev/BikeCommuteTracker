import { test, expect, useMock } from '../../helpers/codevalid-test.js';

test('Several rules matching produce several cards', async ({ page }) => {
  await useMock('GET /api/dashboard/advanced', 'consistency_and_milestone');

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
  const weeklyRow = savingsSection.getByRole('row').filter({ hasText: 'This Week' });
  await expect(weeklyRow).toContainText('20.0 mi');
  await expect(weeklyRow).toContainText('$2.80');
  await expect(weeklyRow).toContainText('$13.40');

  const suggestionsSection = page.getByRole('region', { name: 'Personalized suggestions' });
  await expect(suggestionsSection).toBeVisible();
  await expect(suggestionsSection.getByRole('heading', { name: 'Suggestions' })).toBeVisible();

  const cards = suggestionsSection.getByRole('listitem');
  await expect(cards).toHaveCount(2);

  const consistencyCard = cards.filter({ hasText: 'Great Consistency!' });
  await expect(consistencyCard).toHaveCount(1);
  await expect(consistencyCard).toBeVisible();
  await expect(consistencyCard).toContainText("You've biked 2 time(s) this week — keep it up!");

  const milestoneCard = cards.filter({ hasText: 'Savings Milestone' });
  await expect(milestoneCard).toHaveCount(1);
  await expect(milestoneCard).toBeVisible();
  await expect(milestoneCard).toContainText("You've saved over $10 biking instead of driving!");

  await expect(suggestionsSection.getByText('Comeback Ride')).toHaveCount(0);

  console.log('CODEVALID_TEST_ASSERTION_OK:api_50337938_8');
});
