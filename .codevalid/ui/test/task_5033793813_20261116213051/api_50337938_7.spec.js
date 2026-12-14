import { test, expect, useMock } from '../../helpers/codevalid-test.js';

test('Comeback card text is encouraging, not guilt-inducing', async ({ page }) => {
  await useMock('GET /api/dashboard/advanced', 'comeback_inactive_8_days');

  await page.goto('/login');
  await page.getByLabel('Name').fill('Commuter');
  await page.getByLabel('PIN').fill('1234');
  await page.getByRole('button', { name: 'Log in' }).click();

  const nav = page.getByRole('navigation', { name: 'Main navigation' });
  await expect(nav).toBeVisible();

  await nav.getByRole('link', { name: 'Advanced Stats' }).click();
  await expect(page.getByRole('heading', { name: 'Deep-dive into your savings.' })).toBeVisible();

  const suggestionsSection = page.getByRole('region', { name: 'Personalized suggestions' });
  await expect(suggestionsSection).toBeVisible();

  const comebackCard = suggestionsSection
    .getByRole('listitem')
    .filter({ hasText: 'Comeback Ride' });
  await expect(comebackCard).toHaveCount(1);
  await expect(comebackCard).toBeVisible();

  await expect(comebackCard).toContainText('Comeback Ride');
  await expect(comebackCard).toContainText(/hop back on/i);
  await expect(comebackCard).not.toContainText(
    /shame|guilt|lazy|failed|disappoint|slacking|excuse|fault|blame|pathetic|terrible/i
  );

  console.log('CODEVALID_TEST_ASSERTION_OK:api_50337938_7');
});
