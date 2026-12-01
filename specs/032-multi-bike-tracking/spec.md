# Feature Specification: Multi-Bike Tracking

**Feature Branch**: `032-multi-bike-tracking`

**Created**: 2026-12-01

**Status**: Draft

**Input**: User description: "The user wants to choose what bike they have ridden. A settings option to manage bikes and a fun, dashboard-style bike page (optional picture, name, 4 letter id, serial, starting miles). Bike selection in record/edit ride, presets and import. Option to assign all past rides when a bike is first added. Miles-per-bike pie chart on advanced stats using the 4 letter id as a link. Later: bike components for wear and tear."

## Clarifications

### Session 2026-12-01

- Q: Can a bike be permanently deleted? → A: Retire only (reversible, hidden from selectors, kept in stats); permanent delete only for bikes with no rides.
- Q: Where do the miles-per-bike charts go? → A: A pie on the year stats dashboard that follows its year selector (ride miles for that year), and an all-time pie on the advanced stats page (starting + ride miles). No bike metrics on the main dashboard.
- Q: What characters are allowed in a bike ID? → A: Exactly 4 letters (A–Z) only, stored uppercase.
- Q: Which bike is preselected when recording a ride? → A: The preset's bike if set, otherwise the last-used active bike; editing a ride keeps its saved bike even if retired.
- Q: How are large bike pictures handled? → A: JPEG/PNG/WebP accepted (up to 10 MB uploaded) and automatically shrunk so the stored picture is at most 5 MB.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Manage my bikes (Priority: P1)

A rider opens Settings, chooses to manage bikes, and adds a bike with a name, a unique 4-letter ID, an optional serial number, an optional picture, and an optional starting mileage (miles already ridden before tracking). They can later edit or retire a bike.

**Why this priority**: Nothing else works without bikes existing.

**Independent Test**: Add a bike from Settings, see it on the bikes page, edit its name, and confirm the changes persist after reload.

**Acceptance Scenarios**:

1. **Given** no bikes exist, **When** the rider adds a bike with name "Commuter" and ID "COMM", **Then** the bike appears in their bike list showing its starting mileage as total miles.
2. **Given** a bike with ID "COMM" exists, **When** the rider adds another bike with ID "comm", **Then** the system rejects it as a duplicate.
3. **Given** a bike ID that is not exactly 4 letters (A–Z), including digits or symbols, **When** saving, **Then** the system shows a validation error.
4. **Given** a bike, **When** the rider uploads a picture, **Then** it is shown on the bike's card; without a picture a friendly placeholder is shown.

---

### User Story 2 - Choose a bike when recording or editing a ride (Priority: P1)

When recording or editing a ride, the rider picks which bike they rode. The bike's total miles increase by each ride's distance going forward.

**Why this priority**: This is the core purpose: knowing which bike was ridden.

**Independent Test**: Record a 10-mile ride on a bike with 100 starting miles; the bike shows 110 total miles. Edit the ride to 12 miles or another bike; totals update correctly.

**Acceptance Scenarios**:

1. **Given** the rider has bikes, **When** recording a ride, **Then** a bike selector is offered, preselecting the preset's bike if one is set, otherwise the most recently used active bike.
2. **Given** a ride on bike A, **When** the rider edits it to bike B, **Then** A's total decreases and B's total increases by the ride distance.
3. **Given** a ride is deleted, **When** deletion completes, **Then** its bike's total decreases by the ride distance.
4. **Given** the rider has no bikes, **When** recording a ride, **Then** recording works as before without a bike.

---

### User Story 3 - Fun, dashboard-style bike page (Priority: P2)

Each bike has a visually engaging page in the same style as the dashboard, showing picture, name, 4-letter ID, serial, and total miles (starting miles plus tracked ride miles).

**Why this priority**: Delight and visibility; depends on stories 1–2.

**Independent Test**: Open a bike's page and verify all details and totals display in a dashboard-consistent look, on desktop and phone widths.

**Acceptance Scenarios**:

1. **Given** a bike with rides, **When** the rider opens its page, **Then** they see picture, name, ID, serial, and total miles.
2. **Given** a bike with no picture, **When** viewing, **Then** a placeholder is displayed.

---

### User Story 4 - Assign past rides when first adding a bike (Priority: P2)

When the rider adds their first bike, they are offered the option to assign all existing rides to it.

**Why this priority**: Avoids manual editing of a long ride history.

**Independent Test**: With 20 existing rides without a bike, add the first bike and accept; all 20 rides show that bike and the bike's total includes their miles.

**Acceptance Scenarios**:

1. **Given** existing rides with no bike and no bikes yet, **When** the rider adds the first bike, **Then** the system asks whether to assign all past rides to it.
2. **Given** the rider declines, **When** saving, **Then** past rides remain without a bike.
3. **Given** the rider accepts, **When** saving, **Then** all past rides are assigned and no ride is double-counted in the bike's total.

---

### User Story 5 - Bikes in presets and import (Priority: P2)

Ride presets can include a bike, and ride CSV import can specify the bike per row (by 4-letter ID).

**Why this priority**: Keeps quick entry and bulk entry consistent with manual entry.

**Independent Test**: Create a preset with a bike and use it; import a CSV with bike IDs and confirm rides link to the right bikes.

**Acceptance Scenarios**:

1. **Given** a preset with a bike, **When** used to record a ride, **Then** that bike is preselected.
2. **Given** an import row with a known bike ID, **When** imported, **Then** the ride is linked to that bike.
3. **Given** an import row with an unknown bike ID, **When** validating, **Then** the row is reported as an error; an empty bike value is accepted as no bike.

---

### User Story 6 - Miles per bike on year stats and advanced stats (Priority: P3)

The year stats dashboard shows a pie chart of miles per bike for the selected year, and the advanced stats page shows an all-time miles-per-bike pie chart. Each slice is labeled by the bike's 4-letter ID, which links to that bike's page.

**Why this priority**: Insight on top of the data collected.

**Independent Test**: With rides on two bikes, the pie shows two slices proportional to miles; clicking a label opens that bike's page.

**Acceptance Scenarios**:

1. **Given** rides on multiple bikes, **When** viewing year stats, **Then** a pie chart shows each bike's share of that year's ride miles.
2. **Given** rides without a bike, **When** viewing, **Then** they appear as an "Unassigned" slice without a link.
3. **Given** the rider changes the selected year, **When** applied, **Then** the pie recalculates for that year.
4. **Given** bikes with starting miles, **When** viewing advanced stats, **Then** an all-time pie shows each bike's total miles (starting plus tracked), with no date filter.
5. **Given** a slice labeled by a bike's 4-letter ID, **When** clicked, **Then** that bike's page opens.
6. **Given** the main dashboard, **When** viewed, **Then** it shows no bike metrics.

---

### Edge Cases

- Editing a ride whose bike is retired: the saved bike stays selected and shown; other retired bikes are not offered.
- Retiring a bike that has rides: rides keep their history; a retired bike is hidden from selectors, still shown in stats, and can be un-retired. Permanent deletion is blocked for bikes with rides.
- Starting miles of zero or blank, and non-numeric/negative values (rejected).
- Changing a bike's starting miles after rides exist: total recalculates as starting miles plus tracked ride miles.
- Large images: files over 10 MB, or of an unsupported type, are rejected with a clear message; accepted images are shrunk so the stored picture is at most 5 MB.
- Bike ID uniqueness is per rider and case-insensitive.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Riders MUST be able to add, edit, retire, and un-retire bikes, and permanently delete bikes that have no rides, from a bike management option in Settings.
- **FR-002**: Each bike MUST have a name and a 4-letter (A–Z) ID, stored uppercase and unique per rider (case-insensitive); serial number, picture, and starting miles MUST be optional.
- **FR-003**: Starting miles MUST be non-negative and count toward the bike's total miles.
- **FR-004**: A bike's total miles MUST equal starting miles plus the sum of distances of rides assigned to it, staying correct after ride create, edit, and delete.
- **FR-005**: Recording and editing a ride MUST offer bike selection; bike MUST remain optional.
- **FR-006**: Ride presets MUST support a bike selection that preselects the bike when used.
- **FR-007**: Ride CSV import MUST accept an optional bike ID per row, validating it against the rider's bikes.
- **FR-008**: When a rider adds their first bike and has existing rides, the system MUST offer to assign all past rides to it.
- **FR-009**: A bike page MUST display picture (or placeholder), name, ID, serial, and total miles in a style consistent with the dashboard, usable on phone and desktop.
- **FR-010**: The year stats dashboard MUST include a miles-per-bike pie chart for the selected year (ride miles only), and the advanced stats page MUST include an all-time miles-per-bike pie chart (starting plus ride miles). Slices are labeled by 4-letter ID linking to the bike's page, with an unlinked "Unassigned" slice for rides without a bike. The main dashboard MUST NOT show bike metrics.
- **FR-011**: Riders MUST only see and modify their own bikes.
- **FR-012**: Bike records MUST carry created/updated timestamps (defaulting to the migration run date when no value is supplied) and a version, like rides and presets (the app has no generic audit log); migration-time defaults apply to any row lacking a value.

### Key Entities

- **Bike**: Belongs to a rider; name, 4-letter ID, optional serial, optional picture, starting miles, retired flag.
- **Ride (extended)**: Optionally references one bike.
- **Ride Preset (extended)**: Optionally references one bike.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A rider can add a bike in under 1 minute.
- **SC-002**: Choosing a bike adds no more than one extra interaction to recording a ride, and none when the default is correct.
- **SC-003**: Assigning all past rides to a new bike completes in one confirmation for a history of 1,000 rides.
- **SC-004**: Bike totals match the sum of starting miles and assigned ride distances in 100% of create/edit/delete scenarios.
- **SC-005**: Every bike's page and the pie chart are readable at phone width without horizontal scrolling.

## Assumptions

- Each ride has at most one bike; rides without a bike remain valid.
- Picture (JPEG/PNG/WebP) is a single image per bike, stored locally with the rider's other data.
- "Miles" follows the rider's existing distance unit setting.
- Bike components and wear tracking are out of scope; the bike model should leave room for them later.
- Import files without a bike column keep working unchanged.
