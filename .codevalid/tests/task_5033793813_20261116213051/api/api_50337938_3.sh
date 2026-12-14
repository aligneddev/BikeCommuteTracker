#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

CASE_ID="api_50337938_3"
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="MilestoneCrossRider_${SUFFIX}"
RIDER_PIN="1234"
RIDE_IDS=()

# Given
cv_step Given "register rider, configure settings, and record an initial ride below the milestone threshold" $LINENO

cv_prereq "sign up rider" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 201
USER_ID="$(jq -r '.userId' <<<"$CV_HTTP_BODY")"
_cv_is_int "$USER_ID" || cv_fail "expected numeric userId from signup got '$USER_ID'" $LINENO
AUTH=(-H "X-User-Id: ${USER_ID}")

cv_prereq "save savings settings (MPG=25, mileage rate unset)" $LINENO
cv_http PUT /api/users/me/settings \
  '{"averageCarMpg":25,"yearlyGoalMiles":null,"oilChangePrice":null,"mileageRateCents":null,"locationLabel":null,"latitude":null,"longitude":null}' \
  200 "${AUTH[@]}"

# Initial ride: 10 miles @ 25 MPG and $3.50/gal = $1.40 fuel savings (< $10 threshold)
RIDE_TIME_1="$(date -u -d '-1 day' +%Y-%m-%dT10:00:00)"
cv_prereq "record initial ride below threshold at $RIDE_TIME_1" $LINENO
cv_http POST /api/rides/ \
  "$(jq -nc --arg t "$RIDE_TIME_1" '{rideDateTimeLocal:$t,miles:10,rideMinutes:40,gasPricePerGallon:3.5,weatherUserOverridden:true}')" \
  201 "${AUTH[@]}"
RIDE_ID_1="$(jq -r '.rideId' <<<"$CV_HTTP_BODY")"
_cv_is_int "$RIDE_ID_1" || cv_fail "expected numeric rideId got '$RIDE_ID_1'" $LINENO
RIDE_IDS+=("$RIDE_ID_1")

cv_prereq "verify milestone is initially disabled before crossing threshold" $LINENO
cv_http GET /api/dashboard/advanced "" "${AUTH[@]}"
[ "$CV_HTTP_STATUS" = "200" ] || cv_fail "expected 200 from /api/dashboard/advanced got $CV_HTTP_STATUS" $LINENO
INITIAL_ENABLED="$(jq -r '.suggestions[] | select(.suggestionKey=="milestone") | .isEnabled' <<<"$CV_HTTP_BODY")"
[ "$INITIAL_ENABLED" = "false" ] || cv_fail "expected milestone suggestion isEnabled=false initially got '$INITIAL_ENABLED'" $LINENO

# When
cv_step When "rider logs a ride that brings combined savings across the milestone threshold" $LINENO
# Second ride: 70 miles @ 25 MPG and $3.50/gal = $9.80 fuel savings; combined = $11.20 (crosses $10 threshold)
RIDE_TIME_2="$(date -u +%Y-%m-%dT%H:%M:%S)"
cv_http POST /api/rides/ \
  "$(jq -nc --arg t "$RIDE_TIME_2" '{rideDateTimeLocal:$t,miles:70,rideMinutes:210,gasPricePerGallon:3.5,weatherUserOverridden:true}')" \
  201 "${AUTH[@]}"
RIDE_ID_2="$(jq -r '.rideId' <<<"$CV_HTTP_BODY")"
_cv_is_int "$RIDE_ID_2" || cv_fail "expected numeric rideId got '$RIDE_ID_2'" $LINENO
RIDE_IDS+=("$RIDE_ID_2")

# Then
cv_step Then "suggestions now include an enabled milestone suggestion" $LINENO
cv_http GET /api/dashboard/advanced "" "${AUTH[@]}"
[ "$CV_HTTP_STATUS" = "200" ] || cv_fail "expected 200 from /api/dashboard/advanced got $CV_HTTP_STATUS" $LINENO
BODY="$CV_HTTP_BODY"

COMBINED="$(jq -r '.savingsWindows.allTime.combinedSavings' <<<"$BODY")"
{ [ "$COMBINED" != "null" ] && jq -e '.savingsWindows.allTime.combinedSavings >= 10' <<<"$BODY" >/dev/null; } \
  || cv_fail "expected all-time combinedSavings >= 10 got $COMBINED" $LINENO

MILE_COUNT="$(jq '[.suggestions[]? | select(.suggestionKey=="milestone")] | length' <<<"$BODY")"
[ "$MILE_COUNT" = "1" ] || cv_fail "expected exactly one milestone suggestion got $MILE_COUNT" $LINENO

MILE_ENABLED="$(jq -r '.suggestions[] | select(.suggestionKey=="milestone") | .isEnabled' <<<"$BODY")"
[ "$MILE_ENABLED" = "true" ] || cv_fail "expected milestone suggestion isEnabled=true got '$MILE_ENABLED'" $LINENO

ENABLED_MILE_COUNT="$(jq '[.suggestions[]? | select(.suggestionKey=="milestone" and .isEnabled==true)] | length' <<<"$BODY")"
[ "$ENABLED_MILE_COUNT" = "1" ] || cv_fail "expected exactly one enabled milestone suggestion card got $ENABLED_MILE_COUNT" $LINENO

MILE_TITLE="$(jq -r '.suggestions[] | select(.suggestionKey=="milestone") | .title // ""' <<<"$BODY")"
MILE_DESC="$(jq -r '.suggestions[] | select(.suggestionKey=="milestone") | .description // ""' <<<"$BODY")"
[ -n "$MILE_TITLE" ] || cv_fail "expected non-empty milestone title got empty" $LINENO
[ -n "$MILE_DESC" ] || cv_fail "expected non-empty milestone description got empty" $LINENO
grep -q "10" <<<"$MILE_DESC" || cv_fail "expected milestone description to reflect crossed threshold ($10) got '$MILE_DESC'" $LINENO

BAD_KEYS="$(jq -r '[.suggestions[].suggestionKey | select(. != "consistency" and . != "milestone" and . != "comeback")] | join(",")' <<<"$BODY")"
[ -z "$BAD_KEYS" ] || cv_fail "expected only MVP suggestion types got extra: $BAD_KEYS" $LINENO

# Cleanup
cv_step Cleanup "delete the rides created by this test" $LINENO
for rid in "${RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/${rid}" "${AUTH[@]}" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_50337938_3"
