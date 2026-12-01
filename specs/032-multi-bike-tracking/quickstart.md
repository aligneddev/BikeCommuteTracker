# Quickstart: Multi-Bike Tracking Validation

Prerequisites: DevContainer, `aspire start`, a signed-up rider with a few existing rides.

## Automated

```bash
dotnet test BikeTracking.slnx
cd src/BikeTracking.Frontend && npm run test:unit && npm run test:e2e
```

## Manual scenarios (see [spec.md](spec.md), [contracts](contracts/bikes-api.md), [data model](data-model.md))

1. Settings → Bikes → add "Commuter" / `COMM`, starting miles 100, accept "assign all past rides". Expect all old rides show COMM and total = 100 + their miles.
2. Add `comm` again → duplicate error. Add `AB1C` → format error.
3. Record a 10-mile ride: selector defaults to COMM; bike total +10. Edit to another bike, then delete the ride: totals follow.
4. Create a preset with a bike; using it preselects that bike.
5. Import a CSV with a `BIKE` column: known ID links, unknown ID is a row error, blank is allowed; a CSV without the column still imports.
6. Retire COMM: hidden from selectors, still in pie. Delete is refused while rides exist.
7. Year stats shows the selected-year pie (change the year and it updates); advanced stats shows the all-time pie including starting miles; the main dashboard shows no bike metrics. Clicking a 4-letter label opens that bike's page. Check at phone width.
8. Upload a 9 MB photo: accepted and stored ≤ 5 MB; a 12 MB or GIF file is rejected.
