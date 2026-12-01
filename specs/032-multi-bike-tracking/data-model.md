# Data Model: Multi-Bike Tracking

## Bike (new table `Bikes`)

| Field | Type | Rules |
|-------|------|-------|
| BikeId | long PK | |
| RiderId | long | Required; all queries filter by it |
| Name | string | Required, trimmed, max 60 |
| BikeCode | string(4) | `^[A-Z]{4}$`, stored uppercase; unique with RiderId |
| SerialNumber | string? | Max 60 |
| PicturePath | string? | Relative path from picture storage |
| StartingMiles | decimal | ≥ 0, default 0 |
| IsRetired | bool | Default false |
| CreatedAtUtc / UpdatedAtUtc | DateTime | Required; column default = migration/insert time (`CURRENT_TIMESTAMP`); app sets explicit values on write |
| Version | int | Optimistic version, starts 1 |

Derived (not stored): `TotalMiles = StartingMiles + SUM(ride miles)`, `RideMiles`, `RideCount`.

## Changes to existing tables

- `Rides.BikeId` long? FK → Bikes, restrict delete. Index `(RiderId, BikeId)`.
- `RidePresets.BikeId` long? FK → Bikes, restrict delete.
- `ImportRows.BikeId` long? (resolved bike) and `BikeCodeRaw` string? (original CSV text for error reporting).

## Relationships and transitions

Rider 1—* Bike; Bike 0..1—* Ride/Preset/ImportRow. Bike states: Active ⇄ Retired; Delete only from a state with zero references. Ride bike change moves its miles between bikes automatically via the computed total.

Migration: `AddBikes` (new table + three nullable columns); existing rows keep `BikeId = NULL`.
