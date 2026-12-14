#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case: api_77015292_2 - Unauthenticated user cannot open History
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)-$$"
RIDER_NAME="HistUnauth-${SUFFIX}"
PIN="1234"
RIDE_ID=""
RIDER_ID=""

# Given
cv_step Given "Sign up rider and record a ride so ride history and mileage summaries exist" $LINENO

cv_prereq "Sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${PIN}\"}" 201
RIDER_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')
[[ "$RIDER_ID" =~ ^[0-9]+$ ]] || cv_fail "expected numeric userId got '${RIDER_ID}'" $LINENO

cv_prereq "Record a ride for the rider" $LINENO
TODAY=$(date -u +%Y-%m-%d)
cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${TODAY}T08:00:00\",\"miles\":8.5,\"rideMinutes\":35,\"temperature\":68.0,\"weatherUserOverridden\":true}" 201 -H "X-User-Id: ${RIDER_ID}"
RIDE_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId')
[[ "$RIDE_ID" =~ ^[0-9]+$ ]] || cv_fail "expected numeric rideId got '${RIDE_ID}'" $LINENO

# When
cv_step When "An anonymous visitor attempts to read ride history without signing in" $LINENO
cv_http GET /api/rides/history ""
UNAUTH_STATUS="$CV_HTTP_STATUS"
UNAUTH_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "Request is rejected, returning no rides or mileage summaries, while rider data remains intact" $LINENO

if [ "$UNAUTH_STATUS" = "200" ]; then
  cv_fail "unauthenticated request was allowed with HTTP 200: ${UNAUTH_BODY}" $LINENO
fi

case "$UNAUTH_STATUS" in
  401|403) ;;
  *)
    cv_fail "expected refusal (401 or 403) for unauthenticated GET /api/rides/history, got ${UNAUTH_STATUS}: ${UNAUTH_BODY}" $LINENO
    ;;
esac

if [ -n "$UNAUTH_BODY" ]; then
  if printf '%s' "$UNAUTH_BODY" | grep -q "$RIDE_ID"; then
    cv_fail "unauthenticated response leaked ride ID ${RIDE_ID}: ${UNAUTH_BODY}" $LINENO
  fi
  if printf '%s' "$UNAUTH_BODY" | grep -q '8\.5'; then
    cv_fail "unauthenticated response leaked ride miles 8.5: ${UNAUTH_BODY}" $LINENO
  fi
  if printf '%s' "$UNAUTH_BODY" | jq -e '
      type == "object" and (
        (has("rides") and (.rides | length > 0)) or
        (has("summaries") and (.summaries != null)) or
        (has("filteredTotal") and (.filteredTotal != null))
      )
    ' >/dev/null 2>&1; then
    cv_fail "unauthenticated response returned rides or summaries: ${UNAUTH_BODY}" $LINENO
  fi
fi

# Verify the owner's record is unchanged when read back by its owner
cv_http GET /api/rides/history 200 -H "X-User-Id: ${RIDER_ID}"
OWNER_HIST="$CV_HTTP_BODY"
if ! printf '%s' "$OWNER_HIST" | jq -e --argjson id "$RIDE_ID" '.rides[] | select(.rideId == $id)' >/dev/null 2>&1; then
  cv_fail "expected owner's ride ${RIDE_ID} present in history after unauthenticated request" $LINENO
fi
OWNER_ALL_MILES=$(printf '%s' "$OWNER_HIST" | jq '.summaries.allTime.miles')
jq -n --argjson a "$OWNER_ALL_MILES" --argjson b "8.5" '($a - $b) | fabs < 0.0001' | grep -q true \
  || cv_fail "expected owner all-time miles 8.5 got ${OWNER_ALL_MILES}" $LINENO

# Cleanup
cv_step Cleanup "Delete the ride created by this test" $LINENO
if [ -n "$RIDE_ID" ] && [ -n "$RIDER_ID" ]; then
  cv_http DELETE "/api/rides/${RIDE_ID}" -H "X-User-Id: ${RIDER_ID}" || true
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_77015292_2"
