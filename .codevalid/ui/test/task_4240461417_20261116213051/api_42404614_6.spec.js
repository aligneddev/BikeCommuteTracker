import { test, expect, useMock } from '../../helpers/codevalid-test.js';

async function loginAndOpenHistory(page) {
  await page.goto('/login');
  await page.getByLabel('Name').fill('Alex Rider');
  await page.getByLabel('PIN').fill('123456');
  await page.getByRole('button', { name: 'Log in' }).click();
  await expect(page).toHaveURL(/\/dashboard/);
  await page.goto('/rides/history');
  await expect(page.getByRole('table', { name: 'Ride history table' })).toBeVisible();
}

test('api_42404614_6: Note length limit at 500 characters', async ({ page }) => {
  await useMock('GET /api/rides/history', 'default');
  await useMock('GET /api/rides/gas-price', 'unavailable');
  await useMock('PUT /api/rides/:rideId', 'default');

  const putPayloads = [];
  page.on('request', (req) => {
    if (req.method() === 'PUT' && req.url().includes('/api/rides/101')) {
      putPayloads.push(req.postDataJSON());
    }
  });

  await loginAndOpenHistory(page);

  const table = page.getByRole('table', { name: 'Ride history table' });
  const firstRow = table.locator('tbody tr').first();

  // 500-character note saves and is preserved verbatim
  const note500 = 'N'.repeat(500);
  await firstRow.getByRole('button', { name: 'Edit' }).click();
  const noteInput = firstRow.getByLabel('Notes', { exact: true });
  await noteInput.fill(note500);
  await expect(noteInput).toHaveValue(note500);

  await useMock('GET /api/rides/history', 'after_note_500');
  await firstRow.getByRole('button', { name: 'Save' }).click();

  await expect(firstRow.getByRole('button', { name: 'Edit' })).toBeVisible();
  expect(putPayloads).toHaveLength(1);
  expect(putPayloads[0].note).toBe(note500);

  await firstRow.getByRole('button', { name: 'View ride note' }).click();
  await expect(firstRow.getByRole('tooltip')).toHaveText(note500);

  // 501-character note blocks save, shows validation error, and keeps entered text
  const note501 = 'X'.repeat(501);
  await firstRow.getByRole('button', { name: 'Edit' }).click();
  const noteInputAgain = firstRow.getByLabel('Notes', { exact: true });
  await noteInputAgain.fill(note501);
  await firstRow.getByRole('button', { name: 'Save' }).click();

  await expect(page.getByRole('alert')).toContainText(/500 characters/i);
  await expect(noteInputAgain).toHaveValue(note501);
  await expect(firstRow.getByRole('button', { name: 'Cancel' })).toBeVisible();
  expect(putPayloads).toHaveLength(1);

  console.log('CODEVALID_TEST_ASSERTION_OK:api_42404614_6');
});
