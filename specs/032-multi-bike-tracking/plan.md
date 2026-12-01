# Implementation Plan: Multi-Bike Tracking

**Branch**: `032-multi-bike-tracking` | **Date**: 2026-12-01 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/032-multi-bike-tracking/spec.md`

## Summary

Add a rider-owned `Bike` (name, unique 4-letter ID, optional serial, optional picture, starting miles, retired flag) with a nullable `BikeId` on rides, ride presets and CSV import rows. A bike's total miles is **computed on read** (`StartingMiles + SUM(ride miles)`), never stored, so create/edit/delete of rides cannot drift (SC-004). New `/api/bikes` endpoints, a Settings link to a dashboard-styled bikes page (`/bikes`, `/bikes/:id`), a shared bike selector on record/edit/preset/import, and miles-per-bike pie charts (recharts, already installed): selected-year on the year stats dashboard and all-time on advanced stats (none on the main dashboard). Pictures reuse the receipt file-storage pattern; resizing happens in the browser so no image library is added.

## Technical Context

**Language/Version**: .NET 11 (C# API), F# domain (not touched), TypeScript + React 19

**Primary Dependencies**: ASP.NET Core Minimal API, EF Core SQLite, recharts, xUnit, Vitest + RTL, Playwright. No new packages.

**Storage**: SQLite via EF Core; new `Bikes` table; new nullable `BikeId` on `Rides`, `RidePresets`, `ImportRows`; pictures on disk via a new `IBikePictureStorage` modeled on `FileSystemReceiptStorage`.

**Testing**: `dotnet test BikeTracking.slnx`; `npm run test:unit`; `npm run test:e2e` (in `src/BikeTracking.Frontend`)

**Target Platform**: Local-first web app (Aspire) and Tauri desktop wrapper

**Project Type**: Web application (backend + frontend)

**Performance Goals**: No new SLA; totals are one grouped SUM query per request.

**Constraints**: Per-rider isolation on every query; ID uppercase, exactly 4 letters, unique per rider; starting miles ≥ 0; picture JPEG/PNG/WebP, upload ≤ 10 MB, stored ≤ 5 MB; bike optional everywhere; existing CSVs without a BIKE column keep working.

**Scale/Scope**: Handful of bikes per rider; thousands of rides.

## Constitution Check

| Directive | Status | Notes |
|-----------|--------|-------|
| DevContainer | ✅ PASS | No tooling change |
| Trunk-based + PR | ✅ PASS | Branch `032-multi-bike-tracking`, issue-linked PR |
| TDD mandatory | ✅ PASS | Red tests first: bike rules (ID format, uniqueness), totals after ride create/edit/delete, first-bike backfill, import bike validation, pie data, selector defaulting |
| E2E every PR | ✅ PASS | New `bikes.spec.ts`: add bike, record ride on it, see total, backfill, pie slice link |
| Ports/adapters | ✅ PASS | `IBikePictureStorage` port; services in `Application/Bikes`; endpoints thin |
| Result-style outcomes | ✅ PASS | Validation/duplicate/not-found returned as result values like `RidePresetResult` |
| Relational write model + audit | ✅ PASS | Transactional tables; created/updated/version columns (no generic audit log exists; see spec FR-012) |
| Local-first | ✅ PASS | No external calls |

**Post-design re-check**: ✅ unchanged; one new table, one nullable FK per existing table, one storage port.

## Project Structure

### Documentation (this feature)

```text
specs/032-multi-bike-tracking/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/bikes-api.md
└── tasks.md          # /speckit-tasks
```

### Source Code

```text
src/BikeTracking.Api/
├── Application/Bikes/            # BikeRules, BikeService, IBikePictureStorage
├── Contracts/BikeContracts.cs    # + BikeId on Rides/Presets/Import; MilesByBike on year-stats/advanced contracts
├── Endpoints/BikesEndpoints.cs
├── Infrastructure/Bikes/         # FileSystemBikePictureStorage
└── Infrastructure/Persistence/   # BikeEntity, Rides/Presets/ImportRows BikeId, migration AddBikes
  (touch) Application/Rides/{RecordRide,EditRide,RidePreset,GetRideHistory}Service.cs,
          Application/Imports/{CsvParser,CsvValidationRules,ImportJobProcessor}.cs,
          Application/Dashboard/{GetYearStatsDashboard,GetAdvancedDashboard}Service.cs
src/BikeTracking.Api.Tests/       # Bikes/, Rides/, Imports/, Dashboard/ additions
src/BikeTracking.Frontend/src/
├── pages/bikes/                  # BikesPage, BikePage (+css, tests)
├── components/bike-select/       # shared selector
├── components/bike-pie-chart/    # shared pie, ID labels link to /bikes/:id
├── services/bikes-api.ts
└── (touch) App.tsx, SettingsPage, RecordRidePage, HistoryPage edit, presets UI,
            import-rides page, year-stats-dashboard + advanced-dashboard pages & api types
src/BikeTracking.Frontend/tests/e2e/bikes.spec.ts
```

**Structure Decision**: Existing web-app layout; follow how presets and expenses (receipts) are built.

## Complexity Tracking

No violations.
