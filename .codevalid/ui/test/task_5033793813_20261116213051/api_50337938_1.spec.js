import { test, expect, useMock } from '../../helpers/codevalid-test.js';

function formatLocalDateTime(daysAgo = 0) {
  const date = new Date(Date.now() - daysAgo * 24 * 60 * 60 * 1000);
  const pad = (n) => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}`;
}

test('Rider who rode this week gets a consistency card', async ({ page }) => {
  await useMock('GET /api/dashboard/advanced', 'consistency_active');

  await page.goto('/login');
  await page.getByLabel('Name').fill('Commuter');
  await page.getByLabel('PIN').fill('1234');
  await page.getByRole('button', { name: 'Log in' }).click();

  const nav = page.getByRole('navigation', { name: 'Main navigation' });
  await expect(nav).toBeVisible();

  await nav.getByRole('link', { name: 'Record Ride' }).click();
  await expect(page.getByRole('heading', { name: 'Record a Ride' })).toBeVisible();

  await page.getByLabel('Date & Time').fill(formatLocalDateTime(0));
  await page.getByLabel('Miles (required)').fill('10');
  await page.getByRole('button', { name: 'Record Ride' }).click();
  await expect(
    page.getByRole('status').filter({ hasText: 'Ride recorded successfully' })
  ).toBeVisible();

  await nav.getByRole('link', { name: 'Advanced Stats' }).click();
  await expect(page.getByRole('heading', { name: 'Deep-dive into your savings.' })).toBeVisible();

  const savingsSection = page.getByRole('region', { name: 'Savings breakdown by time window' });
  await expect(savingsSection).toBeVisible();
  const weeklyRow = savingsSection.getByRole('row').filter({ hasText: 'This Week' });
  await expect(weeklyRow).toContainText('10.0 mi');
  await expect(weeklyRow).toContainText('$1.40');
  await expect(weeklyRow).toContainText('$6.70');

  const suggestionsSection = page.getByRole('region', { name: 'Personalized suggestions' });
  await expect(suggestionsSection).toBeVisible();
  await expect(suggestionsSection.getByRole('heading', { name: 'Suggestions' })).toBeVisible();

  const cards = suggestionsSection.getByRole('listitem');
  await expect(cards).toHaveCount(1);
  await expect(cards.first()).toContainText('Great Consistency!');
  await expect(cards.first()).toContainText("You've biked 1 time(s) this week — keep it up!");

  console.log('CODEVALID_TEST_ASSERTION_OK:api_50337938_1');
});
