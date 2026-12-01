import { deflateSync, crc32 } from "node:zlib";
import { expect, test, type Page } from "@playwright/test";
import { createAndLoginUser, uniqueUser } from "./support/auth-helpers";
import { recordRide } from "./support/ride-helpers";

const TEST_PIN = "87654321";

async function addBike(
  page: Page,
  input: { name: string; code: string; startingMiles?: string },
): Promise<void> {
  await page.getByLabel("Name", { exact: true }).fill(input.name);
  await page.getByLabel("Bike ID (4 letters)").fill(input.code);
  await page.getByLabel("Starting miles").fill(input.startingMiles ?? "0");
  await page.getByRole("button", { name: "Save bike" }).click();
}

async function openBikes(page: Page): Promise<void> {
  await page.goto("/bikes");
  await expect(page.getByRole("heading", { name: "Your bikes" })).toBeVisible();
}

/** Builds an incompressible RGB PNG of roughly width*height*3 bytes (stored deflate blocks). */
function noisyPng(width: number, height: number): Buffer {
  const chunk = (type: string, data: Buffer): Buffer => {
    const body = Buffer.concat([Buffer.from(type), data]);
    const length = Buffer.alloc(4);
    length.writeUInt32BE(data.length);
    const checksum = Buffer.alloc(4);
    checksum.writeUInt32BE(crc32(body));
    return Buffer.concat([length, body, checksum]);
  };
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header.set([8, 2, 0, 0, 0], 8); // 8-bit RGB
  const rowLength = width * 3 + 1;
  const raw = Buffer.alloc(rowLength * height);
  for (let row = 0; row < height; row++) {
    for (let i = 1; i < rowLength; i++) raw[row * rowLength + i] = Math.floor(Math.random() * 256);
  }
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk("IHDR", header),
    chunk("IDAT", deflateSync(raw, { level: 0 })),
    chunk("IEND", Buffer.alloc(0)),
  ]);
}

function bikeCard(page: Page, name: string) {
  return page.locator(".bike-card").filter({ hasText: name });
}

test.describe("032-multi-bike-tracking e2e", () => {
  test("manages bikes: add, duplicate rejected, edit, retire, persists after reload", async ({
    page,
  }) => {
    await createAndLoginUser(page, uniqueUser("e2e-bikes-manage"), TEST_PIN);
    await openBikes(page);

    await addBike(page, { name: "Commuter", code: "comm", startingMiles: "100" });
    await expect(page.getByText("Bike saved.")).toBeVisible();
    await expect(bikeCard(page, "Commuter")).toContainText("COMM");
    await expect(bikeCard(page, "Commuter")).toContainText("100 mi");

    await addBike(page, { name: "Other", code: "COMM" });
    await expect(page.getByText(/already have a bike with this id/i)).toBeVisible();

    await addBike(page, { name: "Other", code: "AB1" });
    await expect(page.getByText(/exactly 4 letters/i)).toBeVisible();

    await bikeCard(page, "Commuter").getByRole("button", { name: "Edit Commuter" }).click();
    await page.getByLabel("Name", { exact: true }).fill("Daily");
    await page.getByRole("button", { name: "Save bike" }).click();
    await expect(bikeCard(page, "Daily")).toBeVisible();

    await bikeCard(page, "Daily").getByRole("button", { name: "Retire Daily" }).click();
    await expect(bikeCard(page, "Daily")).toContainText("Retired");

    await page.reload();
    await expect(bikeCard(page, "Daily")).toContainText("Retired");
    await expect(bikeCard(page, "Daily")).toContainText("COMM");
  });

  test("records rides on a bike and totals follow create, edit and delete", async ({
    page,
  }) => {
    await createAndLoginUser(page, uniqueUser("e2e-bikes-rides"), TEST_PIN);
    await openBikes(page);
    await addBike(page, { name: "Commuter", code: "COMM", startingMiles: "100" });
    await expect(page.getByText("Bike saved.")).toBeVisible();
    await addBike(page, { name: "Roadie", code: "ROAD" });
    await expect(bikeCard(page, "Roadie")).toBeVisible();

    await page.goto("/rides/record");
    await page.locator("#bikeId").selectOption({ label: "COMM – Commuter" });
    await page.locator("#miles").fill("10");
    await page.getByRole("button", { name: "Record Ride" }).click();
    await expect(page.getByText(/ride recorded successfully/i)).toBeVisible();

    await openBikes(page);
    await expect(bikeCard(page, "Commuter")).toContainText("110 mi");

    // Move the ride to the other bike from history.
    await page.goto("/rides/history");
    const row = page.locator("tbody tr").first();
    await expect(row).toContainText("COMM");
    await row.getByRole("button", { name: "Edit" }).click();
    await row.locator('select[id^="edit-ride-bike-"]').selectOption({ label: "ROAD – Roadie" });
    await row.getByRole("button", { name: "Save" }).click();
    await expect(page.locator("tbody tr").first()).toContainText("ROAD");

    await openBikes(page);
    await expect(bikeCard(page, "Commuter")).toContainText("100 mi");
    await expect(bikeCard(page, "Roadie")).toContainText("10 mi");

    // Delete the ride: totals follow.
    await page.goto("/rides/history");
    await page.locator("tbody tr").first().getByRole("button", { name: "Delete" }).click();
    await page.getByRole("dialog").getByRole("button", { name: /confirm delete/i }).click();
    await expect(page.getByText(/no rides found/i)).toBeVisible();

    await openBikes(page);
    await expect(bikeCard(page, "Roadie")).toContainText("0 mi");
  });

  test("bike page shows details and works at phone width", async ({ page }) => {
    await page.setViewportSize({ width: 375, height: 800 });
    await createAndLoginUser(page, uniqueUser("e2e-bike-page"), TEST_PIN);
    await openBikes(page);
    await addBike(page, { name: "Commuter", code: "COMM", startingMiles: "42" });
    await expect(bikeCard(page, "Commuter")).toBeVisible();

    await page.getByRole("link", { name: "COMM" }).click();

    await expect(page).toHaveURL(/\/bikes\/\d+$/);
    await expect(page.getByRole("heading", { name: "Commuter" })).toBeVisible();
    await expect(page.getByTestId("bike-picture-placeholder")).toBeVisible();
    await expect(page.locator(".bike-hero-total-value")).toHaveText("42");
    const overflow = await page.evaluate(
      () => document.documentElement.scrollWidth > document.documentElement.clientWidth,
    );
    expect(overflow).toBe(false);
  });

  test("first bike offers to assign existing rides in one step", async ({ page }) => {
    await createAndLoginUser(page, uniqueUser("e2e-bikes-backfill"), TEST_PIN);
    await recordRide(page, { miles: "5" });
    await recordRide(page, { miles: "7" });

    await openBikes(page);
    await addBike(page, { name: "Commuter", code: "COMM", startingMiles: "100" });
    await expect(page.getByText(/2 existing rides/i)).toBeVisible();
    await page.getByRole("button", { name: /yes, assign all/i }).click();

    await expect(page.getByText(/2 rides assigned/i)).toBeVisible();
    await expect(bikeCard(page, "Commuter")).toContainText("112 mi");

    await page.goto("/rides/history");
    for (const row of await page.locator("tbody tr").all()) {
      await expect(row).toContainText("COMM");
    }
  });

  test("preset with a bike preselects it when recording", async ({ page }) => {
    await createAndLoginUser(page, uniqueUser("e2e-bikes-preset"), TEST_PIN);
    await openBikes(page);
    await addBike(page, { name: "Commuter", code: "COMM" });
    await expect(bikeCard(page, "Commuter")).toBeVisible();
    await addBike(page, { name: "Roadie", code: "ROAD" });
    await expect(bikeCard(page, "Roadie")).toBeVisible();

    await page.goto("/settings");
    await page.getByLabel("Preset Name").fill("Road run");
    await page.getByLabel("Duration Minutes").fill("30");
    await page.getByLabel("Miles", { exact: true }).fill("9");
    await page.locator("#presetBikeId").selectOption({ label: "ROAD – Roadie" });
    await page.getByRole("button", { name: "Add Preset" }).click();
    await expect(page.getByText(/preset created\./i)).toBeVisible();

    await page.goto("/rides/record");
    const presetValue = await page
      .locator("#ridePreset option", { hasText: "Road run" })
      .getAttribute("value");
    await page.locator("#ridePreset").selectOption(presetValue!);
    await expect(page.locator("#bikeId")).toHaveValue(/\d+/);
    await expect(page.locator("#bikeId option:checked")).toHaveText("ROAD – Roadie");
  });

  test("CSV import links known bike IDs and flags unknown ones", async ({ page }) => {
    await createAndLoginUser(page, uniqueUser("e2e-bikes-import"), TEST_PIN);
    await openBikes(page);
    await addBike(page, { name: "Commuter", code: "COMM" });
    await expect(bikeCard(page, "Commuter")).toBeVisible();

    await page.goto("/rides/import");
    await page.setInputFiles("#csv-upload-input", {
      name: "rides.csv",
      mimeType: "text/csv",
      buffer: Buffer.from(
        ["Date,Miles,Bike", "2026-01-10,5,comm", "2026-01-11,6,", "2026-01-12,7,NOPE"].join("\n"),
        "utf8",
      ),
    });
    await page.getByRole("button", { name: /preview import/i }).click();

    await expect(page.getByText(/valid rows: 2/i)).toBeVisible();
    await expect(page.getByText(/invalid rows: 1/i)).toBeVisible();
    await expect(page.getByText(/bike: bike 'nope' is not one of your active bikes/i)).toBeVisible();
    await expect(page.getByText("(Bike comm)")).toBeVisible();
  });

  test("bike pies appear on year stats and advanced stats, labels link to the bike, main dashboard has none", async ({
    page,
  }) => {
    await createAndLoginUser(page, uniqueUser("e2e-bikes-pies"), TEST_PIN);
    await openBikes(page);
    await addBike(page, { name: "Commuter", code: "COMM", startingMiles: "50" });
    await expect(page.getByText(/bike saved/i)).toBeVisible();

    await page.goto("/rides/record");
    await page.locator("#bikeId").selectOption({ label: "COMM – Commuter" });
    await page.locator("#miles").fill("10");
    await page.getByRole("button", { name: "Record Ride" }).click();
    await expect(page.getByText(/ride recorded successfully/i)).toBeVisible();

    await page.goto("/dashboard");
    await expect(page.getByTestId("bike-pie-chart")).toHaveCount(0);

    await page.goto("/dashboard/year-stats");
    const yearPie = page.getByTestId("bike-pie-chart");
    await expect(yearPie).toContainText("10 mi (100%)"); // ride miles only
    await yearPie.getByRole("link", { name: "COMM" }).click();
    await expect(page).toHaveURL(/\/bikes\/\d+$/);

    await page.goto("/dashboard/advanced");
    await expect(page.getByTestId("bike-pie-chart")).toContainText("60 mi (100%)"); // 50 starting + 10
  });
  test("pictures: a 9 MB photo is accepted and shrunk, a GIF and a 12 MB file are rejected", async ({
    page,
  }) => {
    await createAndLoginUser(page, uniqueUser("e2e-bikes-picture"), TEST_PIN);
    await openBikes(page);

    await page.locator("#bike-picture").setInputFiles({
      name: "big.png",
      mimeType: "image/png",
      buffer: noisyPng(1700, 1800), // ~9.2 MB
    });
    await addBike(page, { name: "Commuter", code: "COMM" });
    await expect(page.getByText("Bike saved.")).toBeVisible();
    await expect(bikeCard(page, "Commuter").locator("img")).toBeVisible();

    const stored = await page.evaluate(async () => {
      const session = JSON.parse(sessionStorage.getItem("bike_tracking_auth_session") ?? "{}");
      const list = await fetch(`http://localhost:55436/api/bikes`, {
        headers: { "X-User-Id": String(session.userId) },
      }).then((r) => r.json());
      const bikeId = list.bikes[0].bikeId;
      const picture = await fetch(`http://localhost:55436/api/bikes/${bikeId}/picture`, {
        headers: { "X-User-Id": String(session.userId) },
      }).then((r) => r.arrayBuffer());
      return picture.byteLength;
    });
    expect(stored).toBeLessThanOrEqual(5 * 1024 * 1024);

    await page.locator("#bike-picture").setInputFiles({
      name: "anim.gif",
      mimeType: "image/gif",
      buffer: Buffer.from("GIF89a"),
    });
    await addBike(page, { name: "Roadie", code: "ROAD" });
    await expect(page.getByText(/must be a jpeg, png or webp/i)).toBeVisible();

    await page.locator("#bike-picture").setInputFiles({
      name: "huge.png",
      mimeType: "image/png",
      buffer: Buffer.alloc(12 * 1024 * 1024),
    });
    await page.getByRole("button", { name: "Save bike" }).click();
    await expect(page.getByText(/10 mb or smaller/i)).toBeVisible();
    await expect(bikeCard(page, "Roadie")).toHaveCount(0);
  });
});
