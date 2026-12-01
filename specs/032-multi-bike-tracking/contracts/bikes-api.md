# Contract: Bikes API

All routes require the rider session; every query is scoped to the caller's `RiderId`. Errors use the existing `ErrorResponse(code, message)`.

## Bikes

| Method | Route | Purpose |
|--------|-------|---------|
| GET | `/api/bikes?includeRetired=false` | List bikes with totals and `lastUsedBikeId` |
| GET | `/api/bikes/{bikeId}` | One bike with totals |
| POST | `/api/bikes` | Create (`assignPastRides` optional) |
| PUT | `/api/bikes/{bikeId}` | Edit name, code, serial, starting miles, `isRetired` |
| DELETE | `/api/bikes/{bikeId}` | Delete if unreferenced |
| PUT | `/api/bikes/{bikeId}/picture` | Multipart image, JPEG/PNG/WebP, ≤ 5 MB |
| GET | `/api/bikes/{bikeId}/picture` | Image bytes |
| DELETE | `/api/bikes/{bikeId}/picture` | Remove picture |

```text
BikeDto { bikeId, name, bikeCode, serialNumber?, hasPicture, startingMiles, rideMiles, totalMiles, rideCount, isRetired, version }
BikesResponse { bikes: BikeDto[], lastUsedBikeId?: long }
UpsertBikeRequest { name, bikeCode, serialNumber?, startingMiles, isRetired?, assignPastRides? (create only) }
CreateBikeResponse { bike: BikeDto, assignedRideCount: int }
```

Error codes: `VALIDATION_FAILED` (400), `DUPLICATE_BIKE_CODE` (409), `BIKE_HAS_REFERENCES` (409), `NOT_FOUND` (404), `UNSUPPORTED_PICTURE` (400/413).

## Changes to existing contracts (all additive, optional)

- `RecordRideRequest`, `EditRideRequest`: `bikeId?`; unknown/foreign bike → 400 `VALIDATION_FAILED`.
- Ride history item: `bikeId?`, `bikeCode?`.
- `UpsertRidePresetRequest` / `RidePresetDto`: `bikeId?`.
- CSV import: optional `BIKE` column; row result gains `bikeCode?`.
- `YearStatsDashboardResponse.milesByBike`: `{ bikeId?, bikeCode, name, miles }[]` for the selected year, ride miles only; unassigned entry has `bikeId` null.
- `AdvancedDashboardResponse.milesByBike`: same shape, all-time (starting + ride miles; unassigned entry carries ride miles only).
- Main `DashboardResponse` is unchanged.
