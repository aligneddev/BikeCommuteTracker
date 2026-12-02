#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# First suggestion set is gallons avoided and goal progress:
# A rider who has made no prior decisions opens the suggestion flow.
# The suggestions presented are exactly estimated gallons avoided and goal progress,
# and no core metric is offered as a suggestion.
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="cv-suggest2-${SUFFIX}"
RIDER_PIN="4821"
USER_ID=""

auth() { printf 'X-User-Id: %s' "$USER_ID"; }

suggestion_field() {
  # $1 = metricKey, $2 = field; reads from CV_HTTP_BODY
  printf '%s' "$CV_HTTP_BODY" | jq -r --arg k "$1" --arg f "$2" \
    '[.suggestions[] | select(.metricKey == $k)][0][$f] | tostring'
}

# Given
cv_step Given "register a new rider who has made no prior decisions" $LINENO
cv_prereq "sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}"
[ "$CV_HTTP_STATUS" = "201" ] || cv_fail "expected 201 from signup, got $CV_HTTP_STATUS" $LINENO
USER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')"
[[ "$USER_ID" =~ ^[0-9]+$ ]] || cv_fail "expected numeric userId from signup, got '$USER_ID'" $LINENO

# When
cv_step When "the rider opens the suggestion flow" $LINENO
cv_http GET /api/dashboard "" 200 -H "$(auth)"
[ "$CV_HTTP_STATUS" = "200" ] || cv_fail "expected 200 opening suggestion flow, got $CV_HTTP_STATUS" $LINENO

# Then
cv_step Then "presented suggestions are exactly estimated gallons avoided and goal progress, and no core metric is offered" $LINENO
B="$CV_HTTP_BODY"

# 1. Suggestions count is exactly 2
SUGGESTIONS_COUNT="$(printf '%s' "$B" | jq '.suggestions | length')"
[ "$SUGGESTIONS_COUNT" = "2" ] || cv_fail "expected exactly 2 suggestions, got $SUGGESTIONS_COUNT" $LINENO

# 2. Exactly estimated gallons avoided and goal progress are presented
GA_COUNT="$(printf '%s' "$B" | jq '[.suggestions[] | select(.metricKey == "gallonsAvoided")] | length')"
[ "$GA_COUNT" = "1" ] || cv_fail "expected exactly 1 gallonsAvoided suggestion, got $GA_COUNT" $LINENO

GP_COUNT="$(printf '%s' "$B" | jq '[.suggestions[] | select(.metricKey == "goalProgress")] | length')"
[ "$GP_COUNT" = "1" ] || cv_fail "expected exactly 1 goalProgress suggestion, got $GP_COUNT" $LINENO

GA_TITLE="$(suggestion_field gallonsAvoided title)"
[ "$GA_TITLE" = "Gallons Avoided" ] || cv_fail "expected gallonsAvoided title 'Gallons Avoided', got '$GA_TITLE'" $LINENO

GP_TITLE="$(suggestion_field goalProgress title)"
[ "$GP_TITLE" = "Goal Progress" ] || cv_fail "expected goalProgress title 'Goal Progress', got '$GP_TITLE'" $LINENO

# 3. Both suggestions are unapproved / disabled initially for a rider with no prior decisions
GA_EN="$(suggestion_field gallonsAvoided isEnabled)"
[ "$GA_EN" = "false" ] || cv_fail "expected gallonsAvoided isEnabled=false before approval, got $GA_EN" $LINENO

GP_EN="$(suggestion_field goalProgress isEnabled)"
[ "$GP_EN" = "false" ] || cv_fail "expected goalProgress isEnabled=false before approval, got $GP_EN" $LINENO

# 4. No unexpected suggestion keys exist
EXTRA_KEYS="$(printf '%s' "$B" | jq -r '[.suggestions[].metricKey | select(. != "gallonsAvoided" and . != "goalProgress")] | join(",")')"
[ -z "$EXTRA_KEYS" ] || cv_fail "expected only gallonsAvoided and goalProgress suggestions, got extra: $EXTRA_KEYS" $LINENO

# 5. No core metric is offered as a suggestion
# Core metrics: current-month miles, year-to-date miles, all-time miles, mileage-rate savings,
# fuel-economy savings, average temperature, average miles per ride, average ride duration
CORE_METRIC_KEYS=(
  "currentMonthMiles"
  "yearToDateMiles"
  "allTimeMiles"
  "mileageRateSavings"
  "fuelCostAvoided"
  "fuelEconomySavings"
  "averageTemperature"
  "averageMilesPerRide"
  "averageRideMinutes"
  "averageRideDuration"
)
for cmk in "${CORE_METRIC_KEYS[@]}"; do
  offered="$(printf '%s' "$B" | jq --arg k "$cmk" '[.suggestions[] | select(.metricKey == $k)] | length')"
  [ "$offered" = "0" ] || cv_fail "core metric '$cmk' must not be offered as an optional suggestion" $LINENO
done

# 6. Baseline dashboard contains the core metrics outside the suggestions list
printf '%s' "$B" | jq -e '.totals | has("currentMonthMiles") and has("yearToDateMiles") and has("allTimeMiles") and has("moneySaved")' >/dev/null \
  || cv_fail "expected core mileage and savings totals on dashboard" $LINENO
printf '%s' "$B" | jq -e '.averages | has("averageTemperature") and has("averageMilesPerRide") and has("averageRideMinutes")' >/dev/null \
  || cv_fail "expected core averages on dashboard" $LINENO

# Cleanup
cv_step Cleanup "clean up any test state" $LINENO
echo "No user-delete endpoint exists; rider ${RIDER_NAME} remains (unique name)."

echo "CODEVALID_TEST_ASSERTION_OK:api_19853834_2"
