#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case: api_42404614_4 - Missing required field or non-positive miles blocks save
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="ValidRider${SUFFIX}"
RIDER_PIN="4821"
TODAY="$(date -u +%Y-%m-%d)"
ORIG_DT="${TODAY}T07:00:00"

# Given
cv_step Given "Register a rider, log in and record one ride to test validation on edit" $LINENO
cv_prereq "Sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 201
RIDER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')"
[[ "$RIDER_ID" =~ ^[0-9]+$ ]] || cv_fail "expected numeric userId from signup got '${RIDER_ID}'" $LINENO

cv_prereq "Identify rider" $LINENO
cv_http POST /api/users/identify "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 200

cv_prereq "Record original ride (5.0 miles, \$3.10 gas price, original note)" $LINENO
ORIG_BODY=$(jq -nc --arg dt "$ORIG_DT" '{
  rideDateTimeLocal: $dt, miles: 5.0, rideMinutes: 25, temperature: 50,
  gasPricePerGallon: 3.10, note: "original note", weatherUserOverridden: true
}')
cv_http POST /api/rides "$ORIG_BODY" 201 -H "X-User-Id: ${RIDER_ID}"
RIDE_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId')"
[[ "$RIDE_ID" =~ ^[0-9]+$ ]] || cv_fail "expected numeric rideId got '${RIDE_ID}'" $LINENO

cv_prereq "Confirm original ride is in history" $LINENO
cv_http GET "/api/rides/history?from=${TODAY}&to=${TODAY}" 200 -H "X-User-Id: ${RIDER_ID}"
ORIG_MILES=$(printf '%s' "$CV_HTTP_BODY" | jq -r ".rides[] | select(.rideId == ${RIDE_ID}) | .miles")
[ "$(jq -n "${ORIG_MILES:-0} == 5")" = "true" ] || cv_fail "expected original ride miles 5 got '${ORIG_MILES}'" $LINENO

# When
cv_step When "Attempt to save ride edits with non-positive miles (zero and negative)" $LINENO

# 1. Zero miles
EDIT_ZERO_MILES=$(jq -nc --arg dt "$ORIG_DT" '{
  rideDateTimeLocal: $dt, miles: 0, expectedVersion: 1
}')
cv_http PUT "/api/rides/${RIDE_ID}" "$EDIT_ZERO_MILES" 400 -H "X-User-Id: ${RIDER_ID}"
BODY_ZERO="$CV_HTTP_BODY"

# 2. Negative miles
EDIT_NEG_MILES=$(jq -nc --arg dt "$ORIG_DT" '{
  rideDateTimeLocal: $dt, miles: -5.0, expectedVersion: 1
}')
cv_http PUT "/api/rides/${RIDE_ID}" "$EDIT_NEG_MILES" 400 -H "X-User-Id: ${RIDER_ID}"
BODY_NEG="$CV_HTTP_BODY"

# Then
cv_step Then "Both non-positive miles edit attempts are rejected with 400 and the ride remains unchanged" $LINENO

# Verify error code and message for zero miles
ERR_CODE_ZERO=$(printf '%s' "$BODY_ZERO" | jq -r '.code // empty')
[ "$ERR_CODE_ZERO" = "VALIDATION_FAILED" ] || cv_fail "expected code VALIDATION_FAILED got '${ERR_CODE_ZERO}'" $LINENO
echo "$BODY_ZERO" | grep -qi "miles" || cv_fail "expected miles validation message in ${BODY_ZERO}" $LINENO

# Verify error code and message for negative miles
ERR_CODE_NEG=$(printf '%s' "$BODY_NEG" | jq -r '.code // empty')
[ "$ERR_CODE_NEG" = "VALIDATION_FAILED" ] || cv_fail "expected code VALIDATION_FAILED got '${ERR_CODE_NEG}'" $LINENO
echo "$BODY_NEG" | grep -qi "miles" || cv_fail "expected miles validation message in ${BODY_NEG}" $LINENO

# Verify original ride is unchanged in history
cv_http GET "/api/rides/history?from=${TODAY}&to=${TODAY}" 200 -H "X-User-Id: ${RIDER_ID}"
H="$CV_HTTP_BODY"
ROW=$(printf '%s' "$H" | jq -c ".rides[] | select(.rideId == ${RIDE_ID})")
[ -n "$ROW" ] || cv_fail "expected ride ${RIDE_ID} in history got none" $LINENO

ROW_MILES=$(printf '%s' "$ROW" | jq -r '.miles')
[ "$(jq -n "${ROW_MILES:-0} == 5")" = "true" ] || cv_fail "expected ride miles unchanged at 5 got '${ROW_MILES}'" $LINENO

ROW_NOTE=$(printf '%s' "$ROW" | jq -r '.note')
[ "$ROW_NOTE" = "original note" ] || cv_fail "expected ride note unchanged at 'original note' got '${ROW_NOTE}'" $LINENO

ROW_GAS=$(printf '%s' "$ROW" | jq -r '.gasPricePerGallon')
[ "$(jq -n "${ROW_GAS:-0} == 3.10")" = "true" ] || cv_fail "expected ride gasPricePerGallon unchanged at 3.10 got '${ROW_GAS}'" $LINENO

ROW_VER=$(printf '%s' "$ROW" | jq -r '.version // 1')
[ "$ROW_VER" = "1" ] || cv_fail "expected ride version unchanged at 1 got '${ROW_VER}'" $LINENO

# Cleanup
cv_step Cleanup "Delete the ride created by this test" $LINENO
cv_http DELETE "/api/rides/${RIDE_ID}" -H "X-User-Id: ${RIDER_ID}"

echo "CODEVALID_TEST_ASSERTION_OK:api_42404614_4"
