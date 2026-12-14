import { test, expect, useMock } from '../../helpers/codevalid-test.js';

function formatLocalDateTime(daysAgo = 0) {
  const date = new Date(Date.now() - daysAgo * 24 * 60 * 60 * 1000);
  const pad = (n) => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}`;
}

test('Milestone card when combined savings cross the threshold', async ({ page }) => {
  await useMock('GET /api/dashboard/advanced', 'below_milestone');

  await page.goto('/login');
  await page.getByLabel('Name').fill('Commuter');
  await page.getByLabel('PIN').fill('1234');
  await page.getByRole('button', { name: 'Log in' }).click();

  const nav = page.getByRole('navigation', { name: 'Main navigation' });
  await expect(nav).toBeVisible();

  await nav.getByRole('link', { name: 'Advanced Stats' }).click();
  await expect(page.getByRole('heading', { name: 'Deep-dive into your savings.' })).toBeVisible();
  const initialSuggestions = page.getByRole('region', { name: 'Personalized suggestions' });
  await expect(initialSuggestions).toBeVisible();
  await expect(initialSuggestions.getByText('Savings Milestone')).toHaveCount(0);

  await nav.getByRole('link', { name: 'Record Ride' }).click();
  await expect(page.getByRole('heading', { name: 'Record a Ride' })).toBeVisible();

  await page.getByLabel('Date & Time').fill(formatLocalDateTime(0));
  await page.getByLabel('Miles (required)').fill('70');
  await useMock('GET /api/dashboard/advanced', 'milestone_crossed');
  await page.getByRole('button', { name: 'Record Ride' }).click();
  await expect(
    page.getByRole('status').filter({ hasText: 'Ride recorded successfully' })
  ).toBeVisible();

  await nav.getByRole('link', { name: 'Advanced Stats' }).click();
  await expect(page.getByRole('heading', { name: 'Deep-dive into your savings.' })).toBeVisible();

  const savingsSection = page.getByRole('region', { name: 'Savings breakdown by time window' });
  const allTimeRow = savingsSection.getByRole('row').filter({ hasText: 'All Time' });
  await expect(allTimeRow).toContainText('80.0 mi');
  await expect(allTimeRow).toContainText('$11.20');

  const suggestionsSection = page.getByRole('region', { name: 'Personalized suggestions' });
  await expect(suggestionsSection).toBeVisible();
  await expect(suggestionsSection.getByRole('heading', { name: 'Suggestions' })).toBeVisible();

  const milestoneCard = suggestionsSection
    .getByRole('listitem')
    .filter({ hasText: 'Savings Milestone' });
  await expect(milestoneCard).toHaveCount(1);
  await expect(milestoneCard).toBeVisible();
  await expect(milestoneCard).toContainText("You've saved over $10 biking instead of driving!");

  console.log('CODEVALID_TEST_ASSERTION_OK:api_50337938_3');
});
