#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

CASE_ID="api_50337938_2"
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="NoConsistencyRider_${SUFFIX}"
RIDER_PIN="1234"
RIDE_IDS=()

# Given
cv_step Given "register rider, save settings, and record a ride before the current week" $LINENO

cv_prereq "sign up rider" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 201
USER_ID="$(jq -r '.userId' <<<"$CV_HTTP_BODY")"
_cv_is_int "$USER_ID" || cv_fail "expected numeric userId from signup got '$USER_ID'" $LINENO
AUTH=(-H "X-User-Id: ${USER_ID}")

cv_prereq "save savings settings (MPG and mileage rate)" $LINENO
cv_http PUT /api/users/me/settings \
  '{"averageCarMpg":25,"yearlyGoalMiles":null,"oilChangePrice":null,"mileageRateCents":67,"locationLabel":null,"latitude":null,"longitude":null}' \
  200 "${AUTH[@]}"

# Ride dated 14 days ago so it falls strictly before the current calendar week.
PAST_LOCAL="$(date -u -d '-14 days' +%Y-%m-%dT10:00:00)"
cv_prereq "record ride before current week at $PAST_LOCAL" $LINENO
cv_http POST /api/rides/ \
  "$(jq -nc --arg t "$PAST_LOCAL" '{rideDateTimeLocal:$t,miles:10,rideMinutes:40,gasPricePerGallon:3.5,weatherUserOverridden:true}')" \
  201 "${AUTH[@]}"
RIDE_ID="$(jq -r '.rideId' <<<"$CV_HTTP_BODY")"
_cv_is_int "$RIDE_ID" || cv_fail "expected numeric rideId got '$RIDE_ID'" $LINENO
RIDE_IDS+=("$RIDE_ID")

# When
cv_step When "rider views suggestions on the advanced dashboard" $LINENO
cv_http GET /api/dashboard/advanced "" "${AUTH[@]}"

# Then
cv_step Then "no consistency suggestion card is returned as enabled" $LINENO
[ "$CV_HTTP_STATUS" = "200" ] || cv_fail "expected 200 from /api/dashboard/advanced got $CV_HTTP_STATUS" $LINENO
BODY="$CV_HTTP_BODY"

WEEK_COUNT="$(jq -r '.savingsWindows.weekly.rideCount' <<<"$BODY")"
[ "$WEEK_COUNT" = "0" ] || cv_fail "expected weekly rideCount 0 got $WEEK_COUNT" $LINENO

ALL_TIME_COUNT="$(jq -r '.savingsWindows.allTime.rideCount' <<<"$BODY")"
[ "$ALL_TIME_COUNT" -ge 1 ] || cv_fail "expected allTime rideCount >= 1 got $ALL_TIME_COUNT" $LINENO

CONS_ENABLED="$(jq -r '.suggestions[] | select(.suggestionKey=="consistency") | .isEnabled' <<<"$BODY")"
[ "$CONS_ENABLED" = "false" ] || cv_fail "expected consistency suggestion isEnabled=false got '$CONS_ENABLED'" $LINENO

ENABLED_CONS_COUNT="$(jq '[.suggestions[]? | select(.suggestionKey=="consistency" and .isEnabled==true)] | length' <<<"$BODY")"
[ "$ENABLED_CONS_COUNT" = "0" ] || cv_fail "expected 0 enabled consistency suggestion cards got $ENABLED_CONS_COUNT" $LINENO

BAD_KEYS="$(jq -r '[.suggestions[].suggestionKey | select(. != "consistency" and . != "milestone" and . != "comeback")] | join(",")' <<<"$BODY")"
[ -z "$BAD_KEYS" ] || cv_fail "expected only MVP suggestion types got extra: $BAD_KEYS" $LINENO

# Cleanup
cv_step Cleanup "delete the rides created by this test" $LINENO
for rid in "${RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/${rid}" "${AUTH[@]}" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_50337938_2"
