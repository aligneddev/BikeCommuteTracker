#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Viewing suggestions without approving enables nothing
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="cv-suggest4-${SUFFIX}"
RIDER_PIN="4821"
RIDE_DATE="$(date -u +%Y-%m-%d)T00:01:00"
RIDE_ID=""
USER_ID=""

auth() { printf 'X-User-Id: %s' "$USER_ID"; }

suggestion_field() {
  # $1 = metricKey, $2 = field; reads from CV_HTTP_BODY
  printf '%s' "$CV_HTTP_BODY" | jq -r --arg k "$1" --arg f "$2" \
    '[.suggestions[] | select(.metricKey == $k)][0][$f] | tostring'
}

# Given
cv_step Given "register rider, configure settings, record ride, and open suggestion flow without approving" $LINENO
cv_prereq "sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}"
[ "$CV_HTTP_STATUS" = "201" ] || cv_fail "expected 201 from signup, got $CV_HTTP_STATUS" $LINENO
USER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')"
[[ "$USER_ID" =~ ^[0-9]+$ ]] || cv_fail "expected numeric userId from signup, got '$USER_ID'" $LINENO

cv_prereq "save rider settings (car mpg 25, yearly goal 1000, mileage rate 67)" $LINENO
cv_http PUT /api/users/me/settings \
  '{"averageCarMpg":25,"yearlyGoalMiles":1000,"mileageRateCents":67}' \
  -H "$(auth)"
[ "$CV_HTTP_STATUS" = "200" ] || cv_fail "expected 200 saving settings, got $CV_HTTP_STATUS" $LINENO

cv_prereq "record a 10 mile ride" $LINENO
cv_http POST /api/rides \
  "{\"rideDateTimeLocal\":\"${RIDE_DATE}\",\"miles\":10,\"rideMinutes\":40,\"temperature\":60,\"gasPricePerGallon\":3.5,\"weatherUserOverridden\":true}" \
  -H "$(auth)"
case "$CV_HTTP_STATUS" in 200|201) ;; *) cv_fail "expected 200/201 recording ride, got $CV_HTTP_STATUS" $LINENO ;; esac
RIDE_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId')"
[[ "$RIDE_ID" =~ ^[0-9]+$ ]] || cv_fail "expected numeric rideId, got '$RIDE_ID'" $LINENO

cv_prereq "open suggestion flow: system presents optional suggestions to the rider for review" $LINENO
cv_http GET /api/dashboard "" 200 -H "$(auth)"
for key in gallonsAvoided goalProgress; do
  present="$(printf '%s' "$CV_HTTP_BODY" | jq --arg k "$key" '[.suggestions[] | select(.metricKey == $k)] | length')"
  [ "$present" = "1" ] || cv_fail "expected suggestion '$key' presented for review, got count $present" $LINENO
  en="$(suggestion_field "$key" isEnabled)"
  [ "$en" = "false" ] || cv_fail "expected '$key' isEnabled=false when presented for review, got $en" $LINENO
done
echo "Rider leaves the suggestion flow without approving either suggestion."

# When
cv_step When "the rider returns to the dashboard without approving either suggestion" $LINENO
cv_http GET /api/dashboard "" 200 -H "$(auth)"
[ "$CV_HTTP_STATUS" = "200" ] || cv_fail "expected 200 viewing dashboard, got $CV_HTTP_STATUS" $LINENO

# Then
cv_step Then "the dashboard still returns only the core metrics and neither optional metric is enabled" $LINENO
B="$CV_HTTP_BODY"
check() { # $1 jq expr, $2 expected, $3 label
  local got
  got="$(printf '%s' "$B" | jq -r "$1 | tostring")"
  [ "$got" = "$2" ] || cv_fail "expected $3 = $2, got $got" "$4"
}

# 1. Current-month miles
check '.totals.currentMonthMiles.miles' "10" "current-month miles" $LINENO
# 2. Year-to-date miles
check '.totals.yearToDateMiles.miles' "10" "year-to-date miles" $LINENO
# 3. All-time miles
check '.totals.allTimeMiles.miles' "10" "all-time miles" $LINENO
# 4. Mileage-rate savings
check '.totals.moneySaved.mileageRateSavings != null' "true" "mileage-rate savings present" $LINENO
# 5. Fuel-economy savings
check '.totals.moneySaved.fuelCostAvoided != null' "true" "fuel-economy savings present" $LINENO
# 6. Average temperature
check '.averages.averageTemperature' "60" "average temperature" $LINENO
# 7. Average miles per ride
check '.averages.averageMilesPerRide' "10" "average miles per ride" $LINENO
# 8. Average ride duration
check '.averages.averageRideMinutes' "40" "average ride duration" $LINENO

# Presenting suggestions did not enable them: both remain hidden / unapproved
GA_EN="$(suggestion_field gallonsAvoided isEnabled)"
[ "$GA_EN" = "false" ] || cv_fail "expected gallonsAvoided still hidden (isEnabled=false), got $GA_EN" $LINENO

GP_EN="$(suggestion_field goalProgress isEnabled)"
[ "$GP_EN" = "false" ] || cv_fail "expected goalProgress still hidden (isEnabled=false), got $GP_EN" $LINENO

ENABLED_COUNT="$(printf '%s' "$B" | jq '[.suggestions[] | select(.isEnabled == true)] | length')"
[ "$ENABLED_COUNT" = "0" ] || cv_fail "expected 0 enabled suggestions, got $ENABLED_COUNT" $LINENO

# Confirm optional metric keys are not in core totals or averages
for opt in gallonsAvoided goalProgress; do
  in_totals="$(printf '%s' "$B" | jq --arg k "$opt" '.totals | has($k)')"
  [ "$in_totals" = "false" ] || cv_fail "optional metric '$opt' must not be in totals" $LINENO
  in_averages="$(printf '%s' "$B" | jq --arg k "$opt" '.averages | has($k)')"
  [ "$in_averages" = "false" ] || cv_fail "optional metric '$opt' must not be in averages" $LINENO
done

cv_prereq "verify settings confirm neither metric was enabled merely by review" $LINENO
cv_http GET /api/users/me/settings "" 200 -H "$(auth)"
S_GA="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.settings.dashboardGallonsAvoidedEnabled')"
S_GP="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.settings.dashboardGoalProgressEnabled')"
[ "$S_GA" = "false" ] || cv_fail "expected settings dashboardGallonsAvoidedEnabled=false, got $S_GA" $LINENO
[ "$S_GP" = "false" ] || cv_fail "expected settings dashboardGoalProgressEnabled=false, got $S_GP" $LINENO

# Cleanup
cv_step Cleanup "delete the recorded ride and reset any settings" $LINENO
if [ -n "$RIDE_ID" ]; then
  cv_http DELETE "/api/rides/${RIDE_ID}" -H "$(auth)" || true
fi
cv_http PUT /api/users/me/settings '{"dashboardGallonsAvoidedEnabled":false,"dashboardGoalProgressEnabled":false}' -H "$(auth)" || true
echo "No user-delete endpoint exists; rider ${RIDER_NAME} remains (unique name)."

echo "CODEVALID_TEST_ASSERTION_OK:api_19853834_4"
