#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

CASE_ID="api_50337938_4"
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="NoMilestoneRider_${SUFFIX}"
RIDER_PIN="1234"
RIDE_IDS=()

# Given
cv_step Given "register rider, configure settings, and record a ride with savings below the milestone threshold" $LINENO

cv_prereq "sign up rider" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 201
USER_ID="$(jq -r '.userId' <<<"$CV_HTTP_BODY")"
_cv_is_int "$USER_ID" || cv_fail "expected numeric userId from signup got '$USER_ID'" $LINENO
AUTH=(-H "X-User-Id: ${USER_ID}")

cv_prereq "save savings settings (MPG=25, mileage rate unset)" $LINENO
cv_http PUT /api/users/me/settings \
  '{"averageCarMpg":25,"yearlyGoalMiles":null,"oilChangePrice":null,"mileageRateCents":null,"locationLabel":null,"latitude":null,"longitude":null}' \
  200 "${AUTH[@]}"

# Ride: 10 miles @ 25 MPG and $3.50/gal = $1.40 fuel savings (< $10 first milestone threshold)
RIDE_TIME="$(date -u -d '-2 days' +%Y-%m-%dT10:00:00)"
cv_prereq "record ride with savings below threshold at $RIDE_TIME" $LINENO
cv_http POST /api/rides/ \
  "$(jq -nc --arg t "$RIDE_TIME" '{rideDateTimeLocal:$t,miles:10,rideMinutes:40,gasPricePerGallon:3.5,weatherUserOverridden:true}')" \
  201 "${AUTH[@]}"
RIDE_ID="$(jq -r '.rideId' <<<"$CV_HTTP_BODY")"
_cv_is_int "$RIDE_ID" || cv_fail "expected numeric rideId got '$RIDE_ID'" $LINENO
RIDE_IDS+=("$RIDE_ID")

# When
cv_step When "rider whose combined savings have not reached the milestone threshold views suggestions" $LINENO
cv_http GET /api/dashboard/advanced "" "${AUTH[@]}"

# Then
cv_step Then "no milestone suggestion card is returned as enabled" $LINENO
[ "$CV_HTTP_STATUS" = "200" ] || cv_fail "expected 200 from /api/dashboard/advanced got $CV_HTTP_STATUS" $LINENO
BODY="$CV_HTTP_BODY"

COMBINED="$(jq -r '.savingsWindows.allTime.combinedSavings' <<<"$BODY")"
{ [ "$COMBINED" != "null" ] && jq -e '.savingsWindows.allTime.combinedSavings < 10' <<<"$BODY" >/dev/null; } \
  || cv_fail "expected all-time combinedSavings < 10 got $COMBINED" $LINENO

MILE_ENABLED="$(jq -r '.suggestions[] | select(.suggestionKey=="milestone") | .isEnabled' <<<"$BODY")"
[ "$MILE_ENABLED" = "false" ] || cv_fail "expected milestone suggestion isEnabled=false got '$MILE_ENABLED'" $LINENO

ENABLED_MILE_COUNT="$(jq '[.suggestions[]? | select(.suggestionKey=="milestone" and .isEnabled==true)] | length' <<<"$BODY")"
[ "$ENABLED_MILE_COUNT" = "0" ] || cv_fail "expected 0 enabled milestone suggestion cards got $ENABLED_MILE_COUNT" $LINENO

MILE_DESC="$(jq -r '.suggestions[] | select(.suggestionKey=="milestone") | .description // ""' <<<"$BODY")"
[ -n "$MILE_DESC" ] || cv_fail "expected non-empty milestone description got empty" $LINENO
grep -q "10" <<<"$MILE_DESC" || cv_fail "expected milestone description to encourage reaching first milestone ($10) got '$MILE_DESC'" $LINENO

BAD_KEYS="$(jq -r '[.suggestions[].suggestionKey | select(. != "consistency" and . != "milestone" and . != "comeback")] | join(",")' <<<"$BODY")"
[ -z "$BAD_KEYS" ] || cv_fail "expected only MVP suggestion types got extra: $BAD_KEYS" $LINENO

# Cleanup
cv_step Cleanup "delete the rides created by this test" $LINENO
for rid in "${RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/${rid}" "${AUTH[@]}" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_50337938_4"
