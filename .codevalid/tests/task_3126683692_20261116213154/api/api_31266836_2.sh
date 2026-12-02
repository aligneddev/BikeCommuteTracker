#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_31266836_2"
SUFFIX="$(date +%s%N)"
CUR_YEAR="$(date +%Y)"
RIDE_IDS_1=()
RIDE_IDS_2=()

record_ride_1() {
  cv_http POST /api/rides/ "$1" -H "X-User-Id: ${USER1_ID}"
  if [ "$CV_HTTP_STATUS" != "201" ]; then
    cv_fail "expected 201 recording ride for rider 1 got ${CV_HTTP_STATUS}: ${CV_HTTP_BODY}" $LINENO
  fi
  RIDE_IDS_1+=("$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId')")
}

record_ride_2() {
  cv_http POST /api/rides/ "$1" -H "X-User-Id: ${USER2_ID}"
  if [ "$CV_HTTP_STATUS" != "201" ]; then
    cv_fail "expected 201 recording ride for rider 2 got ${CV_HTTP_STATUS}: ${CV_HTTP_BODY}" $LINENO
  fi
  RIDE_IDS_2+=("$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId')")
}

# Given
cv_step Given "a rider with rides in 2022 and 2024 (none in 2023), a rider with rides only in 2022, and a rider with no rides" $LINENO

cv_prereq "sign up rider 1 (rides in 2022 and 2024)" $LINENO
RIDER1_NAME="yr2_r1_${SUFFIX}"
RIDER1_PIN="1324"
cv_http POST /api/users/signup "{\"name\":\"${RIDER1_NAME}\",\"pin\":\"${RIDER1_PIN}\"}"
[ "$CV_HTTP_STATUS" = "201" ] || cv_fail "expected 201 on signup got ${CV_HTTP_STATUS}" $LINENO
USER1_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')"
[ -n "$USER1_ID" ] && [ "$USER1_ID" != "null" ] || cv_fail "expected userId in signup response got ${CV_HTTP_BODY}" $LINENO

cv_prereq "record rides for rider 1 in 2022 and 2024" $LINENO
record_ride_1 '{"rideDateTimeLocal":"2022-05-14T08:30:00","miles":12.5,"rideMinutes":40,"weatherUserOverridden":true}'
record_ride_1 '{"rideDateTimeLocal":"2024-09-20T17:15:00","miles":8.0,"rideMinutes":25,"weatherUserOverridden":true}'

cv_prereq "sign up rider 2 (rides in only one year: 2022)" $LINENO
RIDER2_NAME="yr2_r2_${SUFFIX}"
RIDER2_PIN="5768"
cv_http POST /api/users/signup "{\"name\":\"${RIDER2_NAME}\",\"pin\":\"${RIDER2_PIN}\"}"
[ "$CV_HTTP_STATUS" = "201" ] || cv_fail "expected 201 on signup got ${CV_HTTP_STATUS}" $LINENO
USER2_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')"
[ -n "$USER2_ID" ] && [ "$USER2_ID" != "null" ] || cv_fail "expected userId in signup response got ${CV_HTTP_BODY}" $LINENO

cv_prereq "record ride for rider 2 in only 2022" $LINENO
record_ride_2 '{"rideDateTimeLocal":"2022-07-04T10:00:00","miles":15.0,"rideMinutes":50,"weatherUserOverridden":true}'

cv_prereq "sign up rider 3 (no rides)" $LINENO
RIDER3_NAME="yr2_r3_${SUFFIX}"
RIDER3_PIN="9012"
cv_http POST /api/users/signup "{\"name\":\"${RIDER3_NAME}\",\"pin\":\"${RIDER3_PIN}\"}"
[ "$CV_HTTP_STATUS" = "201" ] || cv_fail "expected 201 on signup got ${CV_HTTP_STATUS}" $LINENO
USER3_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')"
[ -n "$USER3_ID" ] && [ "$USER3_ID" != "null" ] || cv_fail "expected userId in signup response got ${CV_HTTP_BODY}" $LINENO

# When
cv_step When "request available years for each rider" $LINENO

cv_http GET /api/dashboard/year-stats/years "" -H "X-User-Id: ${USER1_ID}"
R1_STATUS="$CV_HTTP_STATUS"
R1_BODY="$CV_HTTP_BODY"

cv_http GET /api/dashboard/year-stats/years "" -H "X-User-Id: ${USER2_ID}"
R2_STATUS="$CV_HTTP_STATUS"
R2_BODY="$CV_HTTP_BODY"

cv_http GET /api/dashboard/year-stats/years "" -H "X-User-Id: ${USER3_ID}"
R3_STATUS="$CV_HTTP_STATUS"
R3_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "selector lists only 2022 and 2024 for rider 1, single choice 2022 for rider 2, and current year fallback for rider 3" $LINENO

[ "$R1_STATUS" = "200" ] || cv_fail "expected 200 for rider 1 years got ${R1_STATUS}: ${R1_BODY}" $LINENO
R1_YEARS="$(printf '%s' "$R1_BODY" | jq -c '.years')"
[ "$R1_YEARS" = "[2024,2022]" ] || cv_fail "expected rider 1 years [2024,2022] got ${R1_YEARS}" $LINENO

R1_HAS_2023="$(printf '%s' "$R1_BODY" | jq '.years | contains([2023])')"
[ "$R1_HAS_2023" = "false" ] || cv_fail "expected rider 1 years to exclude 2023 got ${R1_YEARS}" $LINENO
R1_COUNT="$(printf '%s' "$R1_BODY" | jq '.years | length')"
[ "$R1_COUNT" -eq 2 ] || cv_fail "expected rider 1 years count 2 got ${R1_COUNT}" $LINENO

[ "$R2_STATUS" = "200" ] || cv_fail "expected 200 for rider 2 years got ${R2_STATUS}: ${R2_BODY}" $LINENO
R2_YEARS="$(printf '%s' "$R2_BODY" | jq -c '.years')"
[ "$R2_YEARS" = "[2022]" ] || cv_fail "expected rider 2 years [2022] (single choice) got ${R2_YEARS}" $LINENO
R2_COUNT="$(printf '%s' "$R2_BODY" | jq '.years | length')"
[ "$R2_COUNT" -eq 1 ] || cv_fail "expected rider 2 years count 1 got ${R2_COUNT}" $LINENO

[ "$R3_STATUS" = "200" ] || cv_fail "expected 200 for rider 3 years got ${R3_STATUS}: ${R3_BODY}" $LINENO
R3_YEARS="$(printf '%s' "$R3_BODY" | jq -c '.years')"
[ "$R3_YEARS" = "[${CUR_YEAR}]" ] || cv_fail "expected rider 3 years [${CUR_YEAR}] fallback got ${R3_YEARS}" $LINENO

# Cleanup
cv_step Cleanup "delete recorded rides" $LINENO

for rid in "${RIDE_IDS_1[@]}"; do
  cv_http DELETE "/api/rides/${rid}" "" -H "X-User-Id: ${USER1_ID}" || true
done

for rid in "${RIDE_IDS_2[@]}"; do
  cv_http DELETE "/api/rides/${rid}" "" -H "X-User-Id: ${USER2_ID}" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_31266836_2"
