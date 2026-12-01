# Research: Multi-Bike Tracking

1. **Total miles: computed vs incremented counter**
   - Decision: Compute `StartingMiles + SUM(Rides.Miles WHERE BikeId)` on read.
   - Rationale: Ride edit/delete/import/backfill all change totals; a stored counter would need updating in every path and could drift. Spec wording "incremented in each ride" is met behaviourally.
   - Alternatives: stored `TotalMiles` updated in ride services (drift risk, more code).

2. **Picture storage and resizing**
   - Decision: Store on disk through a new `IBikePictureStorage` copied from the `IReceiptStorage` pattern; shrink in the browser (canvas) before upload; API validates type (JPEG/PNG/WebP) and ≤ 5 MB.
   - Rationale: No image-processing dependency (ImageSharp licensing, System.Drawing is Windows-only). Receipts already enforce a 5 MB cap.
   - Alternatives: server-side resize (new dependency); store blob in SQLite (bloats DB).

3. **Where the pies go**
   - Decision: Year stats dashboard gets a selected-year pie (ride miles); advanced stats gets an all-time pie (starting + ride miles); main dashboard unchanged.
   - Rationale: Year stats already has a year selector, so the per-year pie needs no new control; advanced stats has only fixed windows, so it shows the all-time view. User direction, 2026-12-01.
   - Alternatives: pie on the main dashboard (rejected by user); current-year pie on advanced stats (no filter to drive it).

4. **Bike ID format**: stored uppercase, regex `^[A-Z]{4}$`, unique index on `(RiderId, BikeCode)`.

5. **Retire/delete**: `IsRetired` flag; DELETE only when no rides, presets, or import rows reference it (409 otherwise).

6. **First-bike backfill**: `assignPastRides` flag on create, honored only if the rider has no other bikes; single `UPDATE Rides SET BikeId` for rides with null BikeId, in the same transaction.

7. **Default bike in selector**: API list returns `lastUsedBikeId` (bike of the rider's most recent ride with a bike, if active). Client precedence: preset bike → lastUsedBikeId → none. Editing keeps saved bike.

8. **CSV import**: optional `BIKE` column holding the 4-letter ID, case-insensitive; unknown ID → row validation error; blank → no bike. Resolved at row validation; `BikeId` stored on `ImportRows` and copied to the created ride.

9. **Charts**: recharts `PieChart` (already a dependency); slice label is a `<Link>` to `/bikes/:id`; null-bike slice "Unassigned" unlinked.

10. **Timestamps**: `Bikes.CreatedAtUtc`/`UpdatedAtUtc` get a SQL default of the current time so any row without a value takes the migration run date. No other table gains timestamp columns; `Bikes` is new, so no existing bike rows exist.
