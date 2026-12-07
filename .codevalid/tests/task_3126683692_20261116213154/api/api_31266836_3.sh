#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_31266836_3"
SUFFIX="$(date +%s%N)"
RIDER_NAME="yr3_${SUFFIX}"
RIDER_PIN="3819"
CUR_YEAR="$(date +%Y)"
PAST_YEAR="2019"

# Given
cv_step Given "a rider is signed up with no recorded rides" $LINENO
cv_prereq "sign up rider" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}"
[ "$CV_HTTP_STATUS" = "201" ] || cv_fail "expected 201 on signup got ${CV_HTTP_STATUS}: ${CV_HTTP_BODY}" $LINENO
USER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')"
[ -n "$USER_ID" ] && [ "$USER_ID" != "null" ] || cv_fail "expected userId in signup response got ${CV_HTTP_BODY}" $LINENO

cv_prereq "identify rider" $LINENO
cv_http POST /api/users/identify "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 200

# When
cv_step When "the rider opens the dashboard: fetch available years, fallback current year stats, and past year stats" $LINENO
cv_http GET /api/dashboard/year-stats/years "" -H "X-User-Id: ${USER_ID}"
YEARS_STATUS="$CV_HTTP_STATUS"
YEARS_BODY="$CV_HTTP_BODY"
SELECTED_YEAR="$(printf '%s' "$YEARS_BODY" | jq -r '.years[0] // empty' 2>/dev/null || true)"
[ -n "$SELECTED_YEAR" ] || cv_fail "expected a preselected year in years response got ${YEARS_STATUS}: ${YEARS_BODY}" $LINENO

cv_http GET "/api/dashboard/year-stats?year=${SELECTED_YEAR}" "" -H "X-User-Id: ${USER_ID}"
STATS_STATUS="$CV_HTTP_STATUS"
STATS_BODY="$CV_HTTP_BODY"

cv_http GET "/api/dashboard/year-stats?year=${PAST_YEAR}" "" -H "X-User-Id: ${USER_ID}"
PAST_STATS_STATUS="$CV_HTTP_STATUS"
PAST_STATS_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "selector lists only current year and all charts and stats show explicit empty state" $LINENO
[ "$YEARS_STATUS" = "200" ] || cv_fail "expected 200 for years got ${YEARS_STATUS}: ${YEARS_BODY}" $LINENO
YEARS_LIST="$(printf '%s' "$YEARS_BODY" | jq -c '.years')"
[ "$YEARS_LIST" = "[${CUR_YEAR}]" ] || cv_fail "expected years list [${CUR_YEAR}] got ${YEARS_LIST}" $LINENO
[ "$SELECTED_YEAR" = "$CUR_YEAR" ] || cv_fail "expected selected year ${CUR_YEAR} got ${SELECTED_YEAR}" $LINENO

[ "$STATS_STATUS" = "200" ] || cv_fail "expected 200 for year stats got ${STATS_STATUS}: ${STATS_BODY}" $LINENO
j() { printf '%s' "$STATS_BODY" | jq -r "$1"; }
[ "$(j '.year')" = "$CUR_YEAR" ] || cv_fail "expected year ${CUR_YEAR} got $(j '.year')" $LINENO
[ "$(j '.hasDataForYear')" = "false" ] || cv_fail "expected hasDataForYear false got $(j '.hasDataForYear')" $LINENO

# Totals
TOTAL_MILES="$(j '.totals.totalMiles')"
awk "BEGIN{exit !($TOTAL_MILES == 0)}" || cv_fail "expected totalMiles 0 got ${TOTAL_MILES}" $LINENO
[ "$(j '.totals.totalRideMinutes')" = "0" ] || cv_fail "expected totalRideMinutes 0 got $(j '.totals.totalRideMinutes')" $LINENO
[ "$(j '.totals.totalCombinedSavings')" = "null" ] || cv_fail "expected totalCombinedSavings null got $(j '.totals.totalCombinedSavings')" $LINENO
TOTAL_EXPENSES="$(j '.totals.expenseSummary.totalManualExpenses')"
awk "BEGIN{exit !($TOTAL_EXPENSES == 0)}" || cv_fail "expected totalManualExpenses 0 got ${TOTAL_EXPENSES}" $LINENO

# Mileage chart: 12 months with 0 miles
[ "$(j '.mileageByMonth | length')" -eq 12 ] || cv_fail "expected 12 months in mileageByMonth got $(j '.mileageByMonth | length')" $LINENO
[ "$(j '[.mileageByMonth[].miles] | all(. == 0)')" = "true" ] || cv_fail "expected all months to have 0 miles got $(j '[.mileageByMonth[].miles]')" $LINENO

# Savings chart: 12 months with null savings
[ "$(j '.savingsByMonth | length')" -eq 12 ] || cv_fail "expected 12 months in savingsByMonth got $(j '.savingsByMonth | length')" $LINENO
[ "$(j '[.savingsByMonth[].combinedSavings] | all(. == null)')" = "true" ] || cv_fail "expected all savings to be null got $(j '[.savingsByMonth[].combinedSavings]')" $LINENO

# Difficulty chart: empty state
[ "$(j '.difficulty.hasData')" = "false" ] || cv_fail "expected difficulty.hasData false got $(j '.difficulty.hasData')" $LINENO
[ "$(j '.difficulty.overallAverageDifficulty')" = "null" ] || cv_fail "expected difficulty overallAverage null got $(j '.difficulty.overallAverageDifficulty')" $LINENO
[ "$(j '.difficulty.byMonth | length')" -eq 0 ] || cv_fail "expected empty difficulty byMonth got $(j '.difficulty.byMonth | length')" $LINENO

# Wind resistance chart: empty state
[ "$(j '.windResistance.hasData')" = "false" ] || cv_fail "expected windResistance.hasData false got $(j '.windResistance.hasData')" $LINENO
[ "$(j '.windResistance.bins | length')" -eq 0 ] || cv_fail "expected empty wind bins got $(j '.windResistance.bins | length')" $LINENO

# Verify past year before account existed also returns explicit empty state, no error or blanks
[ "$PAST_STATS_STATUS" = "200" ] || cv_fail "expected 200 for past year stats got ${PAST_STATS_STATUS}: ${PAST_STATS_BODY}" $LINENO
jp() { printf '%s' "$PAST_STATS_BODY" | jq -r "$1"; }
[ "$(jp '.year')" = "$PAST_YEAR" ] || cv_fail "expected past year ${PAST_YEAR} got $(jp '.year')" $LINENO
[ "$(jp '.hasDataForYear')" = "false" ] || cv_fail "expected past year hasDataForYear false got $(jp '.hasDataForYear')" $LINENO
[ "$(jp '.totals.totalMiles')" = "0" ] || cv_fail "expected past year totalMiles 0 got $(jp '.totals.totalMiles')" $LINENO
[ "$(jp '.totals.totalRideMinutes')" = "0" ] || cv_fail "expected past year totalRideMinutes 0 got $(jp '.totals.totalRideMinutes')" $LINENO
[ "$(jp '.difficulty.hasData')" = "false" ] || cv_fail "expected past year difficulty.hasData false got $(jp '.difficulty.hasData')" $LINENO
[ "$(jp '.windResistance.hasData')" = "false" ] || cv_fail "expected past year windResistance.hasData false got $(jp '.windResistance.hasData')" $LINENO

# Cleanup
cv_step Cleanup "no rides were created to remove" $LINENO

echo "CODEVALID_TEST_ASSERTION_OK:api_31266836_3"
