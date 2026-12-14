#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case: api_77015292_3 - Rider sees only their own rides and totals
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)-$$"
RIDER_A_NAME="RiderA-${SUFFIX}"
RIDER_B_NAME="RiderB-${SUFFIX}"
PIN="1234"
RIDER_A_ID=""
RIDER_B_ID=""
RIDER_A_RIDE_IDS=()
RIDER_B_RIDE_IDS=()

num_eq() { jq -n --argjson a "$1" --argjson b "$2" '($a - $b) | fabs < 0.0001' | grep -q true; }

# Given
cv_step Given "Sign up Rider A and Rider B, and record rides with distinct miles and notes for both" $LINENO

cv_prereq "Sign up Rider A" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_A_NAME}\",\"pin\":\"${PIN}\"}" 201
RIDER_A_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')
[[ "$RIDER_A_ID" =~ ^[0-9]+$ ]] || cv_fail "expected numeric userId for Rider A got '${RIDER_A_ID}'" $LINENO

cv_prereq "Sign up Rider B" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_B_NAME}\",\"pin\":\"${PIN}\"}" 201
RIDER_B_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')
[[ "$RIDER_B_ID" =~ ^[0-9]+$ ]] || cv_fail "expected numeric userId for Rider B got '${RIDER_B_ID}'" $LINENO

TODAY=$(date -u +%Y-%m-%d)
A_NOTE="Rider A private ride note ${SUFFIX}"
B_NOTE="Rider B confidential ride note ${SUFFIX}"

cv_prereq "Record Ride 1 for Rider A" $LINENO
BODY_A1=$(jq -nc --arg d "${TODAY}T08:00:00" --arg n "$A_NOTE" \
  '{rideDateTimeLocal: $d, miles: 10.5, rideMinutes: 40, temperature: 65.0, note: $n, weatherUserOverridden: true}')
cv_http POST /api/rides "$BODY_A1" 201 -H "X-User-Id: ${RIDER_A_ID}"
RIDE_A1=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId')
[[ "$RIDE_A1" =~ ^[0-9]+$ ]] || cv_fail "expected numeric rideId for Rider A ride 1 got '${RIDE_A1}'" $LINENO
RIDER_A_RIDE_IDS+=("$RIDE_A1")

cv_prereq "Record Ride 2 for Rider A" $LINENO
BODY_A2=$(jq -nc --arg d "${TODAY}T17:30:00" \
  '{rideDateTimeLocal: $d, miles: 5.5, rideMinutes: 20, temperature: 70.0, weatherUserOverridden: true}')
cv_http POST /api/rides "$BODY_A2" 201 -H "X-User-Id: ${RIDER_A_ID}"
RIDE_A2=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId')
[[ "$RIDE_A2" =~ ^[0-9]+$ ]] || cv_fail "expected numeric rideId for Rider A ride 2 got '${RIDE_A2}'" $LINENO
RIDER_A_RIDE_IDS+=("$RIDE_A2")

cv_prereq "Record Ride 1 for Rider B" $LINENO
BODY_B1=$(jq -nc --arg d "${TODAY}T09:15:00" --arg n "$B_NOTE" \
  '{rideDateTimeLocal: $d, miles: 25.0, rideMinutes: 90, temperature: 62.0, note: $n, weatherUserOverridden: true}')
cv_http POST /api/rides "$BODY_B1" 201 -H "X-User-Id: ${RIDER_B_ID}"
RIDE_B1=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId')
[[ "$RIDE_B1" =~ ^[0-9]+$ ]] || cv_fail "expected numeric rideId for Rider B ride 1 got '${RIDE_B1}'" $LINENO
RIDER_B_RIDE_IDS+=("$RIDE_B1")

cv_prereq "Record Ride 2 for Rider B" $LINENO
BODY_B2=$(jq -nc --arg d "${TODAY}T18:00:00" \
  '{rideDateTimeLocal: $d, miles: 30.0, rideMinutes: 105, temperature: 68.0, weatherUserOverridden: true}')
cv_http POST /api/rides "$BODY_B2" 201 -H "X-User-Id: ${RIDER_B_ID}"
RIDE_B2=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId')
[[ "$RIDE_B2" =~ ^[0-9]+$ ]] || cv_fail "expected numeric rideId for Rider B ride 2 got '${RIDE_B2}'" $LINENO
RIDER_B_RIDE_IDS+=("$RIDE_B2")

# When
cv_step When "Rider A requests ride history (GET /api/rides/history)" $LINENO
cv_http GET /api/rides/history 200 -H "X-User-Id: ${RIDER_A_ID}"
HIST_A="$CV_HTTP_BODY"

# Then
cv_step Then "Rider A's history shows only Rider A's rides and totals, with no Rider B ride data leaked" $LINENO

COUNT_A=$(printf '%s' "$HIST_A" | jq '.rides | length')
[ "$COUNT_A" -eq 2 ] || cv_fail "expected exactly 2 rides in Rider A's grid, got ${COUNT_A}" $LINENO
TOTAL_ROWS_A=$(printf '%s' "$HIST_A" | jq '.totalRows')
[ "$TOTAL_ROWS_A" -eq 2 ] || cv_fail "expected totalRows 2 in Rider A's history, got ${TOTAL_ROWS_A}" $LINENO

for id in "${RIDER_A_RIDE_IDS[@]}"; do
  if ! printf '%s' "$HIST_A" | jq -e --argjson id "$id" '.rides[] | select(.rideId == $id)' >/dev/null 2>&1; then
    cv_fail "expected Rider A ride ${id} present in Rider A grid, not found" $LINENO
  fi
done

for id in "${RIDER_B_RIDE_IDS[@]}"; do
  if printf '%s' "$HIST_A" | jq -e --argjson id "$id" '.rides[] | select(.rideId == $id)' >/dev/null 2>&1; then
    cv_fail "security violation: Rider B ride ${id} was found in Rider A's history grid" $LINENO
  fi
  if printf '%s' "$HIST_A" | jq -e --argjson id "$id" '.. | .rideId? // empty | select(. == $id)' >/dev/null 2>&1; then
    cv_fail "security violation: Rider B ride ID ${id} appeared in Rider A's history response" $LINENO
  fi
done

if printf '%s' "$HIST_A" | grep -q "$B_NOTE"; then
  cv_fail "security violation: Rider B note '${B_NOTE}' leaked in Rider A's history response" $LINENO
fi

EXPECTED_A_MILES=16.0
EXPECTED_A_COUNT=2

TM_A=$(printf '%s' "$HIST_A" | jq '.summaries.thisMonth.miles')
TY_A=$(printf '%s' "$HIST_A" | jq '.summaries.thisYear.miles')
TA_A=$(printf '%s' "$HIST_A" | jq '.summaries.allTime.miles')
FT_A=$(printf '%s' "$HIST_A" | jq '.filteredTotal.miles')
FT_C_A=$(printf '%s' "$HIST_A" | jq '.filteredTotal.rideCount')

num_eq "$TM_A" "$EXPECTED_A_MILES" || cv_fail "expected Rider A thisMonth miles ${EXPECTED_A_MILES} got ${TM_A}" $LINENO
num_eq "$TY_A" "$EXPECTED_A_MILES" || cv_fail "expected Rider A thisYear miles ${EXPECTED_A_MILES} got ${TY_A}" $LINENO
num_eq "$TA_A" "$EXPECTED_A_MILES" || cv_fail "expected Rider A allTime miles ${EXPECTED_A_MILES} got ${TA_A}" $LINENO
num_eq "$FT_A" "$EXPECTED_A_MILES" || cv_fail "expected Rider A filteredTotal miles ${EXPECTED_A_MILES} got ${FT_A}" $LINENO
[ "$FT_C_A" -eq "$EXPECTED_A_COUNT" ] || cv_fail "expected Rider A filteredTotal rideCount ${EXPECTED_A_COUNT} got ${FT_C_A}" $LINENO

cv_http GET /api/rides/history 200 -H "X-User-Id: ${RIDER_B_ID}"
HIST_B="$CV_HTTP_BODY"

COUNT_B=$(printf '%s' "$HIST_B" | jq '.rides | length')
[ "$COUNT_B" -eq 2 ] || cv_fail "expected exactly 2 rides in Rider B's grid, got ${COUNT_B}" $LINENO

for id in "${RIDER_B_RIDE_IDS[@]}"; do
  if ! printf '%s' "$HIST_B" | jq -e --argjson id "$id" '.rides[] | select(.rideId == $id)' >/dev/null 2>&1; then
    cv_fail "expected Rider B ride ${id} present in Rider B grid, not found" $LINENO
  fi
done

EXPECTED_B_MILES=55.0
TA_B=$(printf '%s' "$HIST_B" | jq '.summaries.allTime.miles')
num_eq "$TA_B" "$EXPECTED_B_MILES" || cv_fail "expected Rider B allTime miles ${EXPECTED_B_MILES} got ${TA_B}" $LINENO

# Cleanup
cv_step Cleanup "Delete all test rides for both Rider A and Rider B" $LINENO
for id in "${RIDER_A_RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/${id}" -H "X-User-Id: ${RIDER_A_ID}" || true
done
for id in "${RIDER_B_RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/${id}" -H "X-User-Id: ${RIDER_B_ID}" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_77015292_3"
