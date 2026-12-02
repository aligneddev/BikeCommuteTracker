#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case api_62594327_11: Total riding time is the sum of recorded ride durations only,
# shown with no upper bound (supports > 1,000 hours), and excludes rides without duration.
# Missing duration indicator shows the total may be incomplete.
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)-$$"
RIDER_NAME="ride-time-${SUFFIX}"
RIDER_PIN="4821"
USER_ID=""
RIDE_IDS=()

# Given
cv_step Given "Rider with rides totaling over 1,000 hours and a ride without duration" $LINENO
cv_prereq "Sign up rider" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}"
[ "$CV_HTTP_STATUS" = "201" ] || cv_fail "expected 201 from signup got $CV_HTTP_STATUS" $LINENO
USER_ID="$(jq -r '.userId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$USER_ID" ] || cv_fail "expected userId in signup response" $LINENO

cv_prereq "Sign in rider" $LINENO
cv_http POST /api/users/identify "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 200

TODAY="$(date -u +%Y-%m-%d)"
# 1,042 hours and 30 minutes = 1,042 * 60 + 30 = 62,550 minutes
cv_prereq "Record ride with 62,550 minutes (1,042h 30m)" $LINENO
cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${TODAY}T07:00:00\",\"miles\":25.0,\"rideMinutes\":62550,\"weatherUserOverridden\":false}" 201 -H "X-User-Id: ${USER_ID}"
RIDE_ID_1="$(jq -r '.rideId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$RIDE_ID_1" ] || cv_fail "expected rideId for first ride" $LINENO
RIDE_IDS+=("$RIDE_ID_1")

cv_prereq "Record ride without duration (null rideMinutes)" $LINENO
cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${TODAY}T17:00:00\",\"miles\":15.0,\"weatherUserOverridden\":false}" 201 -H "X-User-Id: ${USER_ID}"
RIDE_ID_2="$(jq -r '.rideId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$RIDE_ID_2" ] || cv_fail "expected rideId for second ride" $LINENO
RIDE_IDS+=("$RIDE_ID_2")

# When
cv_step When "Rider loads the dashboard (GET /api/dashboard)" $LINENO
cv_http GET /api/dashboard "" 200 -H "X-User-Id: ${USER_ID}"
DASH_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "Total riding time sums recorded durations (>1000h) and flags missing duration" $LINENO
TOTAL_MINUTES="$(jq -r '.totals.totalRideMinutes // empty' <<<"$DASH_BODY")"
[ -n "$TOTAL_MINUTES" ] || cv_fail "expected totalRideMinutes in dashboard totals" $LINENO
[ "$TOTAL_MINUTES" = "62550" ] || cv_fail "expected totalRideMinutes=62550 got ${TOTAL_MINUTES}" $LINENO

HOURS=$((TOTAL_MINUTES / 60))
MINS=$((TOTAL_MINUTES % 60))
[ "$HOURS" -gt 1000 ] || cv_fail "expected total hours > 1000, got ${HOURS}" $LINENO
[ "$HOURS" -eq 1042 ] || cv_fail "expected 1042 whole hours, got ${HOURS}" $LINENO
[ "$MINS" -eq 30 ] || cv_fail "expected 30 minutes, got ${MINS}" $LINENO

MISSING_DURATION="$(jq -r '.missingData.ridesMissingDuration // empty' <<<"$DASH_BODY")"
[ -n "$MISSING_DURATION" ] || cv_fail "expected missingData.ridesMissingDuration in dashboard response" $LINENO
[ "$MISSING_DURATION" -ge 1 ] || cv_fail "expected ridesMissingDuration >= 1, got ${MISSING_DURATION}" $LINENO

# Cleanup
cv_step Cleanup "Delete recorded rides" $LINENO
for rid in "${RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/${rid}" "" -H "X-User-Id: ${USER_ID}" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_62594327_11"
