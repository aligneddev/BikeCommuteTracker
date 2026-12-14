#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

CASE_ID="api_50337938_5"
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="ComebackRider_${SUFFIX}"
RIDER_PIN="1234"
RIDE_IDS=()

# Given
cv_step Given "register rider, save settings, and record a ride 8 days ago" $LINENO

cv_prereq "sign up rider" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 201
USER_ID="$(jq -r '.userId' <<<"$CV_HTTP_BODY")"
_cv_is_int "$USER_ID" || cv_fail "expected numeric userId from signup got '$USER_ID'" $LINENO
AUTH=(-H "X-User-Id: ${USER_ID}")

cv_prereq "save savings settings (MPG and mileage rate)" $LINENO
cv_http PUT /api/users/me/settings \
  '{"averageCarMpg":25,"yearlyGoalMiles":null,"oilChangePrice":null,"mileageRateCents":67,"locationLabel":null,"latitude":null,"longitude":null}' \
  200 "${AUTH[@]}"

RIDE_TIME="$(date -u -d '-8 days' +%Y-%m-%dT10:00:00)"
cv_prereq "record ride 8 days ago at $RIDE_TIME" $LINENO
cv_http POST /api/rides/ \
  "$(jq -nc --arg t "$RIDE_TIME" '{rideDateTimeLocal:$t,miles:10,rideMinutes:40,gasPricePerGallon:3.5,weatherUserOverridden:true}')" \
  201 "${AUTH[@]}"
RIDE_ID="$(jq -r '.rideId' <<<"$CV_HTTP_BODY")"
_cv_is_int "$RIDE_ID" || cv_fail "expected numeric rideId got '$RIDE_ID'" $LINENO
RIDE_IDS+=("$RIDE_ID")

# When
cv_step When "rider whose last ride was 8 days ago views suggestions on the advanced dashboard" $LINENO
cv_http GET /api/dashboard/advanced "" "${AUTH[@]}"

# Then
cv_step Then "a comeback suggestion is returned as enabled" $LINENO
[ "$CV_HTTP_STATUS" = "200" ] || cv_fail "expected 200 from /api/dashboard/advanced got $CV_HTTP_STATUS" $LINENO
BODY="$CV_HTTP_BODY"

ALL_TIME_COUNT="$(jq -r '.savingsWindows.allTime.rideCount' <<<"$BODY")"
[ "$ALL_TIME_COUNT" -ge 1 ] || cv_fail "expected allTime rideCount >= 1 got $ALL_TIME_COUNT" $LINENO

COMEBACK_COUNT="$(jq '[.suggestions[]? | select(.suggestionKey=="comeback")] | length' <<<"$BODY")"
[ "$COMEBACK_COUNT" = "1" ] || cv_fail "expected exactly one comeback suggestion got $COMEBACK_COUNT" $LINENO

COMEBACK_ENABLED="$(jq -r '.suggestions[] | select(.suggestionKey=="comeback") | .isEnabled' <<<"$BODY")"
[ "$COMEBACK_ENABLED" = "true" ] || cv_fail "expected comeback suggestion isEnabled=true got '$COMEBACK_ENABLED'" $LINENO

ENABLED_COMEBACK_COUNT="$(jq '[.suggestions[]? | select(.suggestionKey=="comeback" and .isEnabled==true)] | length' <<<"$BODY")"
[ "$ENABLED_COMEBACK_COUNT" = "1" ] || cv_fail "expected exactly one enabled comeback suggestion card got $ENABLED_COMEBACK_COUNT" $LINENO

COMEBACK_TITLE="$(jq -r '.suggestions[] | select(.suggestionKey=="comeback") | .title // ""' <<<"$BODY")"
COMEBACK_DESC="$(jq -r '.suggestions[] | select(.suggestionKey=="comeback") | .description // ""' <<<"$BODY")"
[ -n "$COMEBACK_TITLE" ] || cv_fail "expected non-empty comeback title got empty" $LINENO
[ -n "$COMEBACK_DESC" ] || cv_fail "expected non-empty comeback description got empty" $LINENO
grep -q "8" <<<"$COMEBACK_DESC" || cv_fail "expected comeback description to reflect 8 days of inactivity got '$COMEBACK_DESC'" $LINENO

BAD_KEYS="$(jq -r '[.suggestions[].suggestionKey | select(. != "consistency" and . != "milestone" and . != "comeback")] | join(",")' <<<"$BODY")"
[ -z "$BAD_KEYS" ] || cv_fail "expected only MVP suggestion types got extra: $BAD_KEYS" $LINENO

# Cleanup
cv_step Cleanup "delete the rides created by this test" $LINENO
for rid in "${RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/${rid}" "${AUTH[@]}" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_50337938_5"
