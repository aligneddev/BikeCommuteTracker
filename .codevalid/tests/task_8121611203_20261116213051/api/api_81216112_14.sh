#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_81216112_14"
SUFFIX="$(date +%s%N)"
RIDER_NAME="diff-rider-${SUFFIX}"
RIDER_PIN="1234"
RIDE_ID=""
AUTH=()

# Given
cv_step Given "a signed-up rider" $LINENO

cv_prereq "sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 201
RIDER_ID="$(jq -r '.userId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$RIDER_ID" ] || cv_fail "expected userId in signup response got ${CV_HTTP_BODY}" $LINENO
AUTH=(-H "X-User-Id: ${RIDER_ID}")

# When
cv_step When "rider saves a ride with travel direction North, 15 mph wind from north, and suggested Difficulty 5" $LINENO
RIDE_DT="2026-11-16T08:00:00"
RECORD_BODY="$(jq -nc \
  --arg dt "$RIDE_DT" \
  --argjson mi 10.0 \
  --arg dir "North" \
  --argjson ws 15.0 \
  --argjson wd 0 \
  --argjson diff 5 \
  --argjson ovr true \
  '{rideDateTimeLocal:$dt,miles:$mi,primaryTravelDirection:$dir,windSpeedMph:$ws,windDirectionDeg:$wd,difficulty:$diff,weatherUserOverridden:$ovr}')"
cv_http POST /api/rides "$RECORD_BODY" 201 "${AUTH[@]}"
RIDE_ID="$(jq -r '.rideId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$RIDE_ID" ] && [ "$RIDE_ID" != "0" ] || cv_fail "expected rideId in response got ${CV_HTTP_BODY}" $LINENO

# Then
cv_step Then "saved ride stores Difficulty 5 and WindResistanceRating 3" $LINENO
cv_http GET "/api/rides/history?page=1&pageSize=25" 200 "${AUTH[@]}"
RIDE_ROW="$(jq -c --argjson id "$RIDE_ID" '.rides[] | select(.rideId == $id)' <<<"$CV_HTTP_BODY")"
[ -n "$RIDE_ROW" ] || cv_fail "expected ride ${RIDE_ID} in ride history got ${CV_HTTP_BODY}" $LINENO

jq -e '.difficulty == 5' <<<"$RIDE_ROW" >/dev/null \
  || cv_fail "expected difficulty 5 got $(jq -r '.difficulty' <<<"$RIDE_ROW")" $LINENO
jq -e '.windResistanceRating == 3' <<<"$RIDE_ROW" >/dev/null \
  || cv_fail "expected windResistanceRating 3 got $(jq -r '.windResistanceRating' <<<"$RIDE_ROW")" $LINENO
[ "$(jq -r '.primaryTravelDirection' <<<"$RIDE_ROW")" = "North" ] \
  || cv_fail "expected primaryTravelDirection North got $(jq -r '.primaryTravelDirection' <<<"$RIDE_ROW")" $LINENO
jq -e '.windSpeedMph == 15 or .windSpeedMph == 15.0' <<<"$RIDE_ROW" >/dev/null \
  || cv_fail "expected windSpeedMph 15 got $(jq -r '.windSpeedMph' <<<"$RIDE_ROW")" $LINENO
jq -e '.windDirectionDeg == 0' <<<"$RIDE_ROW" >/dev/null \
  || cv_fail "expected windDirectionDeg 0 got $(jq -r '.windDirectionDeg' <<<"$RIDE_ROW")" $LINENO

# Cleanup
cv_step Cleanup "delete the recorded ride" $LINENO
if [ -n "$RIDE_ID" ]; then
  cv_http DELETE "/api/rides/${RIDE_ID}" "${AUTH[@]}" || true
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_81216112_14"
