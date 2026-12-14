import { test, expect, useMock } from '../../helpers/codevalid-test.js';

function formatLocalDateTime(daysAgo = 0) {
  const date = new Date(Date.now() - daysAgo * 24 * 60 * 60 * 1000);
  const pad = (n) => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T10:00`;
}

test('No comeback card at exactly 7 days of inactivity', async ({ page }) => {
  await useMock('GET /api/dashboard/advanced', 'inactive_7_days');

  await page.goto('/login');
  await page.getByLabel('Name').fill('Commuter');
  await page.getByLabel('PIN').fill('1234');
  await page.getByRole('button', { name: 'Log in' }).click();

  const nav = page.getByRole('navigation', { name: 'Main navigation' });
  await expect(nav).toBeVisible();

  await nav.getByRole('link', { name: 'Record Ride' }).click();
  await expect(page.getByRole('heading', { name: 'Record a Ride' })).toBeVisible();

  await page.getByLabel('Date & Time').fill(formatLocalDateTime(7));
  await page.getByLabel('Miles (required)').fill('10');
  await page.getByRole('button', { name: 'Record Ride' }).click();
  await expect(
    page.getByRole('status').filter({ hasText: 'Ride recorded successfully' })
  ).toBeVisible();

  await nav.getByRole('link', { name: 'Advanced Stats' }).click();
  await expect(page.getByRole('heading', { name: 'Deep-dive into your savings.' })).toBeVisible();

  const savingsSection = page.getByRole('region', { name: 'Savings breakdown by time window' });
  await expect(savingsSection).toBeVisible();
  await expect(savingsSection.getByRole('row').filter({ hasText: 'All Time' })).toContainText('10.0 mi');

  await expect(page.getByText('Comeback Ride')).toHaveCount(0);
  await expect(page.getByRole('region', { name: 'Personalized suggestions' })).toHaveCount(0);

  console.log('CODEVALID_TEST_ASSERTION_OK:api_50337938_6');
});
