#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case: api_77015292_18 - Editing a ride refreshes tiles and filtered total
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="HistEditTotals-${SUFFIX}"
PIN="1234"
RIDE_IDS=()
LAST_RIDE_ID=""

num_eq() { jq -n --argjson a "$1" --argjson b "$2" '($a - $b) | fabs < 0.0001' | grep -q true; }

TODAY=$(date -u +%Y-%m-%d)
YEAR=$(date -u +%Y)
PREV_YEAR=$((YEAR - 1))

# Given
cv_step Given "Sign up rider, record two rides on today and one in previous year" $LINENO
cv_prereq "Sign up rider" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${PIN}\"}" 201
RIDER_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')
[[ "$RIDER_ID" =~ ^[0-9]+$ ]] || cv_fail "expected numeric userId got '${RIDER_ID}'" $LINENO

AUTH=(-H "X-User-Id: ${RIDER_ID}")

record_ride() {
  local dt="$1"
  local miles="$2"
  local body
  body=$(jq -nc --arg dt "$dt" --argjson m "$miles" '{rideDateTimeLocal: $dt, miles: $m, weatherUserOverridden: true}')
  cv_http POST /api/rides "$body" 201 "${AUTH[@]}"
  LAST_RIDE_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId')
  [[ "$LAST_RIDE_ID" =~ ^[0-9]+$ ]] || cv_fail "expected numeric rideId got '${LAST_RIDE_ID}'" $LINENO
  RIDE_IDS+=("$LAST_RIDE_ID")
}

cv_prereq "Record ride 1 on today" $LINENO
record_ride "${TODAY}T08:00:00" 10.0
RIDE_1_ID="$LAST_RIDE_ID"

cv_prereq "Record ride 2 on today" $LINENO
record_ride "${TODAY}T12:00:00" 5.0
RIDE_2_ID="$LAST_RIDE_ID"

cv_prereq "Record ride 3 in previous year" $LINENO
record_ride "${PREV_YEAR}-06-15T10:00:00" 20.0
RIDE_3_ID="$LAST_RIDE_ID"

cv_prereq "Verify baseline history with active filter [TODAY, TODAY]" $LINENO
cv_http GET "/api/rides/history?from=${TODAY}&to=${TODAY}" 200 "${AUTH[@]}"
BASE_HIST="$CV_HTTP_BODY"
num_eq "$(printf '%s' "$BASE_HIST" | jq '.filteredTotal.miles')" 15.0 || cv_fail "baseline filtered total expected 15.0" $LINENO
num_eq "$(printf '%s' "$BASE_HIST" | jq '.summaries.thisMonth.miles')" 15.0 || cv_fail "baseline thisMonth expected 15.0" $LINENO
num_eq "$(printf '%s' "$BASE_HIST" | jq '.summaries.thisYear.miles')" 15.0 || cv_fail "baseline thisYear expected 15.0" $LINENO
num_eq "$(printf '%s' "$BASE_HIST" | jq '.summaries.allTime.miles')" 35.0 || cv_fail "baseline allTime expected 35.0" $LINENO
[ "$(printf '%s' "$BASE_HIST" | jq '.rides | length')" -eq 2 ] || cv_fail "baseline visible rides expected 2" $LINENO

# When
cv_step When "Rider edits ride 1 miles to 14.0 and edits ride 2 date to previous year outside the filter range" $LINENO
EDIT1_BODY=$(jq -nc --arg dt "${TODAY}T08:00:00" '{
  rideDateTimeLocal: $dt, miles: 14.0, expectedVersion: 1, weatherUserOverridden: true
}')
cv_http PUT "/api/rides/${RIDE_1_ID}" "$EDIT1_BODY" 200 "${AUTH[@]}"

EDIT2_BODY=$(jq -nc --arg dt "${PREV_YEAR}-07-20T12:00:00" '{
  rideDateTimeLocal: $dt, miles: 6.0, expectedVersion: 1, weatherUserOverridden: true
}')
cv_http PUT "/api/rides/${RIDE_2_ID}" "$EDIT2_BODY" 200 "${AUTH[@]}"

# Then
cv_step Then "Month, year, all-time tiles and filtered total are recalculated; out-of-range ride is removed from filtered grid" $LINENO
cv_http GET "/api/rides/history?from=${TODAY}&to=${TODAY}" 200 "${AUTH[@]}"
HIST="$CV_HTTP_BODY"

if printf '%s' "$HIST" | jq -e --argjson id "$RIDE_2_ID" '.rides[] | select(.rideId == $id)' >/dev/null; then
  cv_fail "expected ride ${RIDE_2_ID} removed from filtered grid after moving date outside range" $LINENO
fi

R1_ROW=$(printf '%s' "$HIST" | jq -c --argjson id "$RIDE_1_ID" '.rides[] | select(.rideId == $id)')
[ -n "$R1_ROW" ] || cv_fail "expected ride ${RIDE_1_ID} in filtered grid" $LINENO
num_eq "$(printf '%s' "$R1_ROW" | jq '.miles')" 14.0 || cv_fail "expected ride ${RIDE_1_ID} miles 14.0 got $(printf '%s' "$R1_ROW" | jq '.miles')" $LINENO

VISIBLE_COUNT=$(printf '%s' "$HIST" | jq '.rides | length')
[ "$VISIBLE_COUNT" -eq 1 ] || cv_fail "expected 1 visible ride in filtered grid got ${VISIBLE_COUNT}" $LINENO

FILTERED_TOTAL=$(printf '%s' "$HIST" | jq '.filteredTotal.miles')
num_eq "$FILTERED_TOTAL" 14.0 || cv_fail "expected filtered total 14.0 got ${FILTERED_TOTAL}" $LINENO
GRID_SUM=$(printf '%s' "$HIST" | jq '[.rides[].miles] | add')
num_eq "$GRID_SUM" "$FILTERED_TOTAL" || cv_fail "expected visible grid sum ${FILTERED_TOTAL} got ${GRID_SUM}" $LINENO

THIS_MONTH=$(printf '%s' "$HIST" | jq '.summaries.thisMonth.miles')
num_eq "$THIS_MONTH" 14.0 || cv_fail "expected thisMonth 14.0 got ${THIS_MONTH}" $LINENO

THIS_YEAR=$(printf '%s' "$HIST" | jq '.summaries.thisYear.miles')
num_eq "$THIS_YEAR" 14.0 || cv_fail "expected thisYear 14.0 got ${THIS_YEAR}" $LINENO

ALL_TIME=$(printf '%s' "$HIST" | jq '.summaries.allTime.miles')
num_eq "$ALL_TIME" 40.0 || cv_fail "expected allTime 40.0 got ${ALL_TIME}" $LINENO

cv_http GET /api/rides/history 200 "${AUTH[@]}"
ALL_HIST="$CV_HTTP_BODY"
UNFILTERED_TOTAL=$(printf '%s' "$ALL_HIST" | jq '.filteredTotal.miles')
num_eq "$UNFILTERED_TOTAL" 40.0 || cv_fail "expected unfiltered total miles 40.0 got ${UNFILTERED_TOTAL}" $LINENO
UNFILTERED_COUNT=$(printf '%s' "$ALL_HIST" | jq '.rides | length')
[ "$UNFILTERED_COUNT" -eq 3 ] || cv_fail "expected 3 rides in unfiltered grid got ${UNFILTERED_COUNT}" $LINENO

# Cleanup
cv_step Cleanup "Delete rides created by this test" $LINENO
for id in "${RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/${id}" "${AUTH[@]}" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_77015292_18"
