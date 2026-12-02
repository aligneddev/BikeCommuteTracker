#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case: api_77015292_14 - Filtering by date range shows inclusive rides and total
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="HistRange-${SUFFIX}"
PIN="1234"
RIDE_IDS=()
LAST_RIDE_ID=""

num_eq() { jq -n --argjson a "$1" --argjson b "$2" '($a - $b) | fabs < 0.0001' | grep -q true; }

DATE_BEFORE="2026-05-01"
DATE_START="2026-05-10"
DATE_MID="2026-05-15"
DATE_END="2026-05-20"
DATE_AFTER="2026-05-25"

# Given
cv_step Given "Sign up rider and record rides before, on start date, in range, on end date, and after range" $LINENO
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

cv_prereq "Record ride 1 before range (${DATE_BEFORE})" $LINENO
record_ride "${DATE_BEFORE}T08:00:00" 3.5
RIDE_BEFORE_ID="$LAST_RIDE_ID"

cv_prereq "Record ride 2 on start date (${DATE_START})" $LINENO
record_ride "${DATE_START}T09:00:00" 5.0
RIDE_START_ID="$LAST_RIDE_ID"

cv_prereq "Record ride 3 in range (${DATE_MID})" $LINENO
record_ride "${DATE_MID}T12:00:00" 7.25
RIDE_MID_ID="$LAST_RIDE_ID"

cv_prereq "Record ride 4 on end date (${DATE_END})" $LINENO
record_ride "${DATE_END}T16:30:00" 6.25
RIDE_END_ID="$LAST_RIDE_ID"

cv_prereq "Record ride 5 after range (${DATE_AFTER})" $LINENO
record_ride "${DATE_AFTER}T18:00:00" 4.0
RIDE_AFTER_ID="$LAST_RIDE_ID"

EXPECTED_FILTERED_MILES=18.5
EXPECTED_ALL_TIME_MILES=26.0

# When
cv_step When "Rider sets start and end date to filter ride history" $LINENO
cv_http GET "/api/rides/history?from=${DATE_START}&to=${DATE_END}&page=1&pageSize=50" 200 "${AUTH[@]}"
HIST="$CV_HTTP_BODY"

# Then
cv_step Then "Grid shows only rides within inclusive range [start, end] and total equals sum of visible rides" $LINENO
FILTERED_MILES=$(printf '%s' "$HIST" | jq '.filteredTotal.miles')
num_eq "$FILTERED_MILES" "$EXPECTED_FILTERED_MILES" || cv_fail "expected filtered total ${EXPECTED_FILTERED_MILES} got ${FILTERED_MILES}" $LINENO

FILTERED_COUNT=$(printf '%s' "$HIST" | jq '.filteredTotal.rideCount')
[ "$FILTERED_COUNT" -eq 3 ] || cv_fail "expected filtered rideCount 3 got ${FILTERED_COUNT}" $LINENO

GRID_COUNT=$(printf '%s' "$HIST" | jq '.rides | length')
[ "$GRID_COUNT" -eq 3 ] || cv_fail "expected 3 visible rides in grid got ${GRID_COUNT}" $LINENO

GRID_SUM=$(printf '%s' "$HIST" | jq '[.rides[].miles] | add')
num_eq "$GRID_SUM" "$EXPECTED_FILTERED_MILES" || cv_fail "expected grid sum ${EXPECTED_FILTERED_MILES} got ${GRID_SUM}" $LINENO

printf '%s' "$HIST" | jq -e --argjson id "$RIDE_START_ID" '.rides[] | select(.rideId == $id)' >/dev/null \
  || cv_fail "expected start-date ride ${RIDE_START_ID} included in filtered grid" $LINENO

printf '%s' "$HIST" | jq -e --argjson id "$RIDE_MID_ID" '.rides[] | select(.rideId == $id)' >/dev/null \
  || cv_fail "expected mid-range ride ${RIDE_MID_ID} included in filtered grid" $LINENO

printf '%s' "$HIST" | jq -e --argjson id "$RIDE_END_ID" '.rides[] | select(.rideId == $id)' >/dev/null \
  || cv_fail "expected end-date ride ${RIDE_END_ID} included in filtered grid" $LINENO

if printf '%s' "$HIST" | jq -e --argjson id "$RIDE_BEFORE_ID" '.rides[] | select(.rideId == $id)' >/dev/null; then
  cv_fail "expected before-range ride ${RIDE_BEFORE_ID} excluded from grid" $LINENO
fi

if printf '%s' "$HIST" | jq -e --argjson id "$RIDE_AFTER_ID" '.rides[] | select(.rideId == $id)' >/dev/null; then
  cv_fail "expected after-range ride ${RIDE_AFTER_ID} excluded from grid" $LINENO
fi

cv_http GET /api/rides/history 200 "${AUTH[@]}"
UNFILTERED_HIST="$CV_HTTP_BODY"

UNFILTERED_TOTAL=$(printf '%s' "$UNFILTERED_HIST" | jq '.filteredTotal.miles')
ALL_TIME_TOTAL=$(printf '%s' "$UNFILTERED_HIST" | jq '.summaries.allTime.miles')
num_eq "$UNFILTERED_TOTAL" "$EXPECTED_ALL_TIME_MILES" || cv_fail "expected unfiltered total miles ${EXPECTED_ALL_TIME_MILES} got ${UNFILTERED_TOTAL}" $LINENO
num_eq "$ALL_TIME_TOTAL" "$EXPECTED_ALL_TIME_MILES" || cv_fail "expected all-time miles ${EXPECTED_ALL_TIME_MILES} got ${ALL_TIME_TOTAL}" $LINENO

UNFILTERED_COUNT=$(printf '%s' "$UNFILTERED_HIST" | jq '.rides | length')
[ "$UNFILTERED_COUNT" -eq 5 ] || cv_fail "expected 5 rides in unfiltered grid got ${UNFILTERED_COUNT}" $LINENO

UNFILTERED_SUM=$(printf '%s' "$UNFILTERED_HIST" | jq '[.rides[].miles] | add')
num_eq "$UNFILTERED_SUM" "$EXPECTED_ALL_TIME_MILES" || cv_fail "expected unfiltered visible sum ${EXPECTED_ALL_TIME_MILES} got ${UNFILTERED_SUM}" $LINENO

# Cleanup
cv_step Cleanup "Delete rides created by this test" $LINENO
for id in "${RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/${id}" "${AUTH[@]}" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_77015292_14"
