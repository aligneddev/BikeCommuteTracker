---

description: "Task list for Multi-Bike Tracking"
---

# Tasks: Multi-Bike Tracking

**Input**: Design documents from `/specs/032-multi-bike-tracking/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/bikes-api.md, quickstart.md

**Tests**: The constitution mandates TDD and E2E on every PR. Every test task is REQUIRED, MUST be written first, and MUST FAIL before its implementation task starts.

**Organization**: Grouped by user story (US1 manage bikes P1, US2 ride selection P1, US3 bike page P2, US4 first-bike backfill P2, US5 presets + import P2, US6 pies P3).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Parallelizable (different files, no dependency on unfinished tasks)
- **[Story]**: US1–US6; none for Setup/Foundational/Polish

## Path Conventions

- API: `src/BikeTracking.Api/`; API tests: `src/BikeTracking.Api.Tests/`
- Frontend: `src/BikeTracking.Frontend/src/`; unit tests sit next to sources; E2E in `src/BikeTracking.Frontend/tests/e2e/`

---

## Phase 1: Setup

- [ ] T001 Run `dotnet test BikeTracking.slnx` and `cd src/BikeTracking.Frontend && npm run test:unit` to confirm a clean baseline (no code changes)

---

## Phase 2: Foundational (blocks all stories)

**Purpose**: Schema, entity, contracts, picture-storage port, and route registration.

- [ ] T002 Create `BikeEntity` in `src/BikeTracking.Api/Infrastructure/Persistence/Entities/BikeEntity.cs` per data-model.md (BikeId, RiderId, Name, BikeCode, SerialNumber, PicturePath, StartingMiles, IsRetired, CreatedAtUtc, UpdatedAtUtc, Version)
- [ ] T003 Add nullable `BikeId` to `RideEntity.cs`, `RidePresetEntity.cs`, and `BikeId` + `BikeCodeRaw` to `ImportRowEntity.cs` in `src/BikeTracking.Api/Infrastructure/Persistence/Entities/`
- [ ] T004 Register `DbSet<Bike>` and mappings in `src/BikeTracking.Api/Infrastructure/Persistence/BikeTrackingDbContext.cs`: unique index `(RiderId, BikeCode)`, check `^[A-Z]{4}$` on BikeCode, check `StartingMiles >= 0`, `CreatedAtUtc`/`UpdatedAtUtc` default `CURRENT_TIMESTAMP`, FKs from Rides/RidePresets restrict-delete, index `(RiderId, BikeId)` on Rides
- [ ] T005 Add EF migration `AddBikes` in `src/BikeTracking.Api/Infrastructure/Persistence/Migrations/` (new table + three nullable columns; existing rows keep NULL) and update `BikeTrackingDbContextModelSnapshot.cs`
- [ ] T006 [P] Create contracts in `src/BikeTracking.Api/Contracts/BikeContracts.cs` per contracts/bikes-api.md (`BikeDto`, `BikesResponse`, `UpsertBikeRequest`, `CreateBikeResponse`, `MilesByBikeItem`) and add `BikeCodes` error constants
- [ ] T007 [P] Create `IBikePictureStorage` in `src/BikeTracking.Api/Application/Bikes/IBikePictureStorage.cs` (Save/Delete/Get, mirroring `IReceiptStorage`) and `FileSystemBikePictureStorage` in `src/BikeTracking.Api/Infrastructure/Bikes/FileSystemBikePictureStorage.cs`
- [ ] T008 Create empty `BikesEndpoints.MapBikesEndpoints()` in `src/BikeTracking.Api/Endpoints/BikesEndpoints.cs`, then register it and `IBikePictureStorage`/`IBikeService` DI in `src/BikeTracking.Api/Program.cs`
- [ ] T009 [P] Create frontend API client skeleton and types in `src/BikeTracking.Frontend/src/services/bikes-api.ts` (list/get/create/update/delete, picture upload/get/delete)

**Checkpoint**: `dotnet build BikeTracking.slnx` passes; migration applies to a fresh SQLite DB.

---

## Phase 3: User Story 1 - Manage my bikes (P1) 🎯 MVP

**Goal**: Add, edit, retire/un-retire, and delete (unreferenced) bikes from Settings, with optional picture.

**Independent Test**: Add a bike, edit its name, reload and see it persisted; duplicate and malformed IDs are rejected.

### Tests (write first, must fail)

- [ ] T010 [P] [US1] `BikeRules` unit tests (uppercase normalization, `^[A-Z]{4}$`, name required/max 60, serial max 60, starting miles ≥ 0) in `src/BikeTracking.Api.Tests/Bikes/BikeRulesTests.cs`
- [ ] T011 [P] [US1] `BikeService` tests (create, duplicate code case-insensitive, per-rider isolation, edit, retire/un-retire, delete blocked when referenced → `BIKE_HAS_REFERENCES`, delete allowed when unreferenced, timestamps/version set) in `src/BikeTracking.Api.Tests/Bikes/BikeServiceTests.cs`
- [ ] T012 [P] [US1] Endpoint tests (auth required, other rider's bike → 404, picture type/size rejection with `UNSUPPORTED_PICTURE`, picture round-trip) in `src/BikeTracking.Api.Tests/Bikes/BikesEndpointsTests.cs`
- [ ] T013 [P] [US1] Frontend tests for the bikes list/manage page in `src/BikeTracking.Frontend/src/pages/bikes/BikesPage.test.tsx` and picture-shrink util in `src/BikeTracking.Frontend/src/utils/shrinkImage.test.ts` (JPEG/PNG/WebP accepted, >10 MB rejected, output ≤ 5 MB)

### Implementation

- [ ] T014 [US1] Implement `BikeRules` in `src/BikeTracking.Api/Application/Bikes/BikeRules.cs`
- [ ] T015 [US1] Implement `IBikeService`/`BikeService` (CRUD, retire, delete guard, Result-style outcomes, computed `rideMiles`/`totalMiles`/`rideCount`, `lastUsedBikeId`) in `src/BikeTracking.Api/Application/Bikes/BikeService.cs`
- [ ] T016 [US1] Implement endpoints GET list, GET one, POST, PUT, DELETE, and picture PUT/GET/DELETE (JPEG/PNG/WebP, ≤ 5 MB) in `src/BikeTracking.Api/Endpoints/BikesEndpoints.cs`
- [ ] T017 [P] [US1] Implement `shrinkImage` util (canvas downscale/re-encode to ≤ 5 MB, reject > 10 MB or wrong type) in `src/BikeTracking.Frontend/src/utils/shrinkImage.ts`
- [ ] T018 [US1] Build `BikesPage` (list, add/edit form, retire toggle, delete, picture upload with placeholder) in `src/BikeTracking.Frontend/src/pages/bikes/BikesPage.tsx` + `BikesPage.css`
- [ ] T019 [US1] Add route `/bikes` in `src/BikeTracking.Frontend/src/App.tsx` and a "Manage bikes" link in `src/BikeTracking.Frontend/src/pages/settings/SettingsPage.tsx`
- [ ] T020 [US1] E2E: add bike, duplicate rejected, edit, retire, reload persists in `src/BikeTracking.Frontend/tests/e2e/bikes.spec.ts`

**Checkpoint**: US1 works alone.

---

## Phase 4: User Story 2 - Choose a bike when recording/editing a ride (P1)

**Goal**: Optional bike on record/edit; totals follow create/edit/delete.

**Independent Test**: 100 starting miles + 10-mile ride = 110; edit to another bike or delete and totals follow.

### Tests (write first, must fail)

- [ ] T021 [P] [US2] Record/edit service tests (valid bike saved, foreign/unknown bike rejected, retired bike rejected on create but kept on edit of a ride already using it, totals after create/edit/delete) in `src/BikeTracking.Api.Tests/Application/RidesApplicationServiceTests.RecordRide.cs`, `RidesApplicationServiceTests.Edit.cs`, and `src/BikeTracking.Api.Tests/Application/Rides/DeleteRideHandlerTests.cs`
- [ ] T022 [P] [US2] History tests returning `bikeId`/`bikeCode` in `src/BikeTracking.Api.Tests/Application/RidesApplicationServiceTests.History.cs`
- [ ] T023 [P] [US2] `BikeSelect` component tests (active bikes only, saved retired bike shown on edit, "No bike" option, default precedence preset → `lastUsedBikeId` → none) in `src/BikeTracking.Frontend/src/components/bike-select/BikeSelect.test.tsx`; update `RecordRidePage.test.tsx` and `HistoryPage.test.tsx`

### Implementation

- [ ] T024 [US2] Add `BikeId` to record/edit request contracts and history item in `src/BikeTracking.Api/Contracts/RidesContracts.cs`
- [ ] T025 [US2] Validate and persist `BikeId` (rider-owned, not retired unless unchanged) in `src/BikeTracking.Api/Application/Rides/RecordRideService.cs` and `EditRideService.cs`; return bike fields in `GetRideHistoryService.cs`
- [ ] T026 [P] [US2] Build `BikeSelect` in `src/BikeTracking.Frontend/src/components/bike-select/BikeSelect.tsx`
- [ ] T027 [US2] Wire `BikeSelect` into `src/BikeTracking.Frontend/src/pages/RecordRidePage.tsx` and the edit form in `src/BikeTracking.Frontend/src/pages/HistoryPage.tsx`; show bike code in history rows; update `src/BikeTracking.Frontend/src/services/ridesService.ts` types
- [ ] T028 [US2] E2E: record ride on a bike, total increases, edit to another bike, delete ride, totals correct in `src/BikeTracking.Frontend/tests/e2e/bikes.spec.ts`

---

## Phase 5: User Story 3 - Fun, dashboard-style bike page (P2)

**Goal**: Per-bike page with picture, name, ID, serial, total miles in dashboard styling.

**Independent Test**: Open `/bikes/:id`; all details show, placeholder without picture, no horizontal scroll at phone width.

### Tests (write first, must fail)

- [ ] T029 [P] [US3] `BikePage` tests (details, placeholder, total miles, not-found, retired badge) in `src/BikeTracking.Frontend/src/pages/bikes/BikePage.test.tsx`

### Implementation

- [ ] T030 [US3] Build `BikePage` reusing dashboard card styles (see `src/BikeTracking.Frontend/src/components/dashboard/DashboardSummaryCard.tsx`) in `src/BikeTracking.Frontend/src/pages/bikes/BikePage.tsx` + `BikePage.css`
- [ ] T031 [US3] Add route `/bikes/:bikeId` in `src/BikeTracking.Frontend/src/App.tsx`; make cards on `BikesPage` link to it
- [ ] T032 [US3] E2E: open bike page from list, verify details and phone-width layout in `src/BikeTracking.Frontend/tests/e2e/bikes.spec.ts`

---

## Phase 6: User Story 4 - Assign past rides on first bike (P2)

**Goal**: First bike offers to assign all existing rides in one confirmation.

**Independent Test**: With 20 unassigned rides, accept on first bike; all 20 assigned, no double count.

### Tests (write first, must fail)

- [ ] T033 [P] [US4] Service tests (flag honored only when rider has no other bikes, only null-bike rides updated, single transaction, `assignedRideCount`, decline leaves rides unassigned, second bike ignores flag) in `src/BikeTracking.Api.Tests/Bikes/BikeServiceBackfillTests.cs`
- [ ] T034 [P] [US4] Frontend test for the confirm prompt (shown only for first bike with existing rides) in `src/BikeTracking.Frontend/src/pages/bikes/BikesPage.test.tsx`

### Implementation

- [ ] T035 [US4] Implement `assignPastRides` in `BikeService.CreateAsync` (`src/BikeTracking.Api/Application/Bikes/BikeService.cs`) using one transactional `ExecuteUpdateAsync`
- [ ] T036 [US4] Add the confirm step to the add-bike flow in `src/BikeTracking.Frontend/src/pages/bikes/BikesPage.tsx`
- [ ] T037 [US4] E2E: seed rides, add first bike, accept, history shows the bike on all rides in `src/BikeTracking.Frontend/tests/e2e/bikes.spec.ts`

---

## Phase 7: User Story 5 - Bikes in presets and import (P2)

**Goal**: Presets carry a bike; CSV import accepts an optional `BIKE` column.

**Independent Test**: Preset preselects its bike; import links known IDs, flags unknown IDs, still accepts files without the column.

### Tests (write first, must fail)

- [ ] T038 [P] [US5] Preset service tests (create/update/list with `BikeId`, foreign bike rejected) in `src/BikeTracking.Api.Tests/Application/Rides/RidePresetServiceBikeTests.cs`
- [ ] T039 [P] [US5] CSV tests (BIKE header optional, case-insensitive ID, unknown ID → row error, blank OK, no column unchanged, created ride gets `BikeId`) in `src/BikeTracking.Api.Tests/Application/Imports/CsvParserTests.cs`, `CsvRideImportServiceTests.cs`, and `CsvRideImportServicePreviewTests.cs`
- [ ] T040 [P] [US5] Frontend tests: preset form bike select (`src/BikeTracking.Frontend/src/pages/settings/SettingsPage.test.tsx`), preset use preselects bike (`RecordRidePage.test.tsx`), import preview shows bike errors (`src/BikeTracking.Frontend/src/pages/import-rides/ImportRidesPage.test.tsx`)

### Implementation

- [ ] T041 [US5] Add `BikeId` to preset contracts/DTOs in `src/BikeTracking.Api/Contracts/RidesContracts.cs` and persist/validate in `src/BikeTracking.Api/Application/Rides/RidePresetService.cs`
- [ ] T042 [US5] Parse optional `BIKE` column in `src/BikeTracking.Api/Application/Imports/CsvParser.cs`; validate against rider's bikes in `CsvValidationRules.cs`; persist `BikeId`/`BikeCodeRaw` on rows and copy to rides in `ImportJobProcessor.cs`; add `bikeCode` to import contracts in `src/BikeTracking.Api/Contracts/ImportContracts.cs`
- [ ] T043 [P] [US5] Update `SampleCsvGenerator.cs` in `src/BikeTracking.Api/Application/Imports/` to include an optional BIKE column and `RidesEndpoints` csv-sample docs if they list columns
- [ ] T044 [US5] Add `BikeSelect` to the preset form in `SettingsPage.tsx`, apply preset bike in `RecordRidePage.tsx`, show bike column/errors in `ImportRidesPage.tsx`
- [ ] T045 [US5] E2E: preset with bike preselects; CSV import with BIKE column in `src/BikeTracking.Frontend/tests/e2e/bikes.spec.ts` and `import-rides.spec.ts`

---

## Phase 8: User Story 6 - Miles per bike pies (P3)

**Goal**: Year stats pie (selected year, ride miles); advanced stats pie (all-time, starting + ride miles); labels are 4-letter ID links; none on the main dashboard.

**Independent Test**: Two bikes plus unassigned rides produce proportional slices; year change updates the year pie; label click opens the bike page; main dashboard unchanged.

### Tests (write first, must fail)

- [ ] T046 [P] [US6] Year stats service tests (selected-year ride miles per bike, Unassigned entry, other riders excluded) in `src/BikeTracking.Api.Tests/Application/Dashboard/GetYearStatsDashboardServiceTests.cs`
- [ ] T047 [P] [US6] Advanced service tests (all-time starting + ride miles, retired bikes included, Unassigned carries ride miles only) in `src/BikeTracking.Api.Tests/Application/Dashboard/GetAdvancedDashboardServiceTests.cs`; assert `GetDashboardServiceTests.cs` response has no bike data
- [ ] T048 [P] [US6] `BikePieChart` component tests (slices, ID label links to `/bikes/:id`, Unassigned unlinked, empty state) in `src/BikeTracking.Frontend/src/components/bike-pie-chart/BikePieChart.test.tsx`; page tests in `year-stats-dashboard-page.test.tsx` and `advanced-dashboard-page.test.tsx`

### Implementation

- [ ] T049 [US6] Add `MilesByBike` to `YearStatsDashboardResponse` and `AdvancedDashboardResponse` in `src/BikeTracking.Api/Contracts/DashboardContracts.cs` and `AdvancedDashboardContracts.cs`
- [ ] T050 [US6] Compute it in `src/BikeTracking.Api/Application/Dashboard/GetYearStatsDashboardService.cs` and `GetAdvancedDashboardService.cs` (one grouped query each, filtered by `RiderId`)
- [ ] T051 [P] [US6] Build `BikePieChart` with recharts in `src/BikeTracking.Frontend/src/components/bike-pie-chart/BikePieChart.tsx`
- [ ] T052 [US6] Render it in `src/BikeTracking.Frontend/src/pages/year-stats-dashboard/year-stats-dashboard-page.tsx` and `src/BikeTracking.Frontend/src/pages/advanced-dashboard/advanced-dashboard-page.tsx`; update `dashboard-api.ts` and `advanced-dashboard-api.ts` types
- [ ] T053 [US6] E2E: pies appear, year change updates year pie, label link opens bike page, main dashboard has no bike chart in `src/BikeTracking.Frontend/tests/e2e/bikes.spec.ts`, `year-stats-dashboard.spec.ts`, `savings-calculation.spec.ts`

---

## Phase 9: Polish

- [ ] T054 [P] Add a "Bikes" nav link in `src/BikeTracking.Frontend/src/components/app-header/app-header.tsx`
- [ ] T055 [P] Add bike code to ride CSV export in `src/BikeTracking.Api/Application/Export/CsvRowBuilder.cs` with a test in `src/BikeTracking.Api.Tests/Application/Export/CsvRowBuilderTests.cs` (keeps export/import round-trippable)
- [ ] T056 Run `dotnet test BikeTracking.slnx`, `npm run test:unit`, `npm run test:e2e`, `npm run lint`; walk through quickstart.md scenarios 1–8
- [ ] T057 Update `specs/REGISTRY.md` with feature 032 and README feature list if it enumerates features

---

## Dependencies & Order

- Phase 1 → Phase 2 (blocks everything) → stories.
- US1 first (bikes must exist). US2 depends on US1. US3 depends on US1. US4 depends on US1 and US2 (assigned rides display). US5 depends on US1 and US2's `BikeSelect`. US6 depends on US1 (links) and rides having bikes.
- US3, US4, US5, US6 are independent of each other once US1 and US2 are done.
- Within a story: tests (fail) → backend → frontend → E2E.

## Parallel examples

- Phase 2: T006, T007, T009 together.
- US1 tests: T010–T013 together; T017 beside T015.
- After US2: US3, US4, US5, and US6 backend/test tasks can proceed in parallel by different people.

## Implementation Strategy

MVP = Phases 1–4 (US1 + US2): bikes exist and can be chosen per ride with correct totals. Then add US4 (backfill) for existing riders, US3 (page polish), US5, and US6 in any order, checking each story's independent test before moving on.
