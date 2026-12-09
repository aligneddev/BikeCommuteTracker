#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_31266836_4"
SUFFIX="$(date +%s%N)"
RIDER_NAME="yr4_${SUFFIX}"
RIDER_PIN="7291"
CUR_YEAR="$(date +%Y)"
PREV_YEAR_1="$((CUR_YEAR - 1))"
PREV_YEAR_2="$((CUR_YEAR - 2))"
RIDE_IDS=()

record_ride() {
  cv_http POST /api/rides/ "$1" -H "X-User-Id: ${USER_ID}"
  if [ "$CV_HTTP_STATUS" != "201" ]; then
    cv_fail "expected 201 recording ride got ${CV_HTTP_STATUS}: ${CV_HTTP_BODY}" $LINENO
  fi
  RIDE_IDS+=("$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId')")
}

# Given
cv_step Given "a rider with rides in the current year and earlier years" $LINENO
cv_prereq "sign up rider" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}"
[ "$CV_HTTP_STATUS" = "201" ] || cv_fail "expected 201 on signup got ${CV_HTTP_STATUS}: ${CV_HTTP_BODY}" $LINENO
USER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')"
[ -n "$USER_ID" ] && [ "$USER_ID" != "null" ] || cv_fail "expected userId in signup response got ${CV_HTTP_BODY}" $LINENO

cv_prereq "identify rider" $LINENO
cv_http POST /api/users/identify "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 200

cv_prereq "record rides in current year and earlier years" $LINENO
record_ride "{\"rideDateTimeLocal\":\"${CUR_YEAR}-04-10T08:00:00\",\"miles\":10,\"rideMinutes\":45,\"weatherUserOverridden\":true}"
record_ride "{\"rideDateTimeLocal\":\"${PREV_YEAR_1}-05-15T08:00:00\",\"miles\":15,\"rideMinutes\":60,\"weatherUserOverridden\":true}"
record_ride "{\"rideDateTimeLocal\":\"${PREV_YEAR_2}-06-20T08:00:00\",\"miles\":20,\"rideMinutes\":75,\"weatherUserOverridden\":true}"

# When
cv_step When "the rider opens the dashboard: load selectable years and stats for the default selected year" $LINENO
cv_http GET /api/dashboard/year-stats/years "" -H "X-User-Id: ${USER_ID}"
YEARS_STATUS="$CV_HTTP_STATUS"
YEARS_BODY="$CV_HTTP_BODY"
SELECTED_YEAR="$(printf '%s' "$YEARS_BODY" | jq -r '.years[0] // empty' 2>/dev/null || true)"
[ -n "$SELECTED_YEAR" ] || cv_fail "expected a preselected year in years response got ${YEARS_STATUS}: ${YEARS_BODY}" $LINENO

cv_http GET "/api/dashboard/year-stats?year=${SELECTED_YEAR}" "" -H "X-User-Id: ${USER_ID}"
STATS_STATUS="$CV_HTTP_STATUS"
STATS_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "current year is selected by default and its year-scoped stats are returned" $LINENO
[ "$YEARS_STATUS" = "200" ] || cv_fail "expected 200 for years got ${YEARS_STATUS}: ${YEARS_BODY}" $LINENO
YEARS_LIST="$(printf '%s' "$YEARS_BODY" | jq -c '.years')"
[ "$YEARS_LIST" = "[${CUR_YEAR},${PREV_YEAR_1},${PREV_YEAR_2}]" ] || cv_fail "expected years [${CUR_YEAR},${PREV_YEAR_1},${PREV_YEAR_2}] got ${YEARS_LIST}" $LINENO
[ "$SELECTED_YEAR" = "$CUR_YEAR" ] || cv_fail "expected default selected year ${CUR_YEAR} got ${SELECTED_YEAR}" $LINENO

[ "$STATS_STATUS" = "200" ] || cv_fail "expected 200 for year stats got ${STATS_STATUS}: ${STATS_BODY}" $LINENO
j() { printf '%s' "$STATS_BODY" | jq -r "$1"; }
[ "$(j '.year')" = "$CUR_YEAR" ] || cv_fail "expected year ${CUR_YEAR} got $(j '.year')" $LINENO
[ "$(j '.hasDataForYear')" = "true" ] || cv_fail "expected hasDataForYear true got $(j '.hasDataForYear')" $LINENO

TOTAL_MILES="$(j '.totals.totalMiles')"
awk "BEGIN{exit !($TOTAL_MILES == 10)}" || cv_fail "expected totalMiles 10 (current year only) got ${TOTAL_MILES}" $LINENO
[ "$(j '.totals.totalRideMinutes')" = "45" ] || cv_fail "expected totalRideMinutes 45 (current year only) got $(j '.totals.totalRideMinutes')" $LINENO

# Cleanup
cv_step Cleanup "delete the rider's recorded rides" $LINENO
for rid in "${RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/${rid}" "" -H "X-User-Id: ${USER_ID}" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_31266836_4"
