#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case api_22670402_3: Anonymous user cannot import rides by submitting a file directly.
# A user who is not logged in submits a CSV straight to the import action, without opening the page.
# No rides are created and no preview data is returned.
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="AnonImport${SUFFIX: -10}"
RIDER_PIN="4826"
CREATED_RIDE_IDS=""

# Given
cv_step Given "a registered rider and a valid CSV payload prepared for upload" $LINENO
cv_prereq "sign up rider" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 201
RIDER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')"
[ -n "$RIDER_ID" ] && [ "$RIDER_ID" != "null" ] || cv_fail "expected userId from signup got '$RIDER_ID'" $LINENO
AUTH=(-H "X-User-Id: $RIDER_ID")

cv_prereq "verify initial ride count is zero" $LINENO
cv_http GET "/api/rides/history?page=1&pageSize=50" "" 200 "${AUTH[@]}"
INITIAL_COUNT="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rides | length')"
[ "$INITIAL_COUNT" = "0" ] || cv_fail "expected 0 initial rides got $INITIAL_COUNT" $LINENO

CSV_CONTENT=$'Date,Miles,Time,Temp,Tags,Notes,Difficulty,Direction\n'
CSV_CONTENT+=$'2025-03-03,12.5,45,38,"commute","Anonymous ride attempt",3,East\n'
CSV_B64="$(printf '%s' "$CSV_CONTENT" | base64 | tr -d '\n')"
PREVIEW_BODY="$(jq -nc --arg f "rides-${SUFFIX}.csv" --arg c "$CSV_B64" '{fileName:$f,contentBase64:$c}')"

# When
cv_step When "an anonymous caller submits the CSV directly to the import upload action" $LINENO
cv_http POST /api/imports/preview "$PREVIEW_BODY"
UNAUTH_STATUS="$CV_HTTP_STATUS"
UNAUTH_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "the anonymous upload is rejected, no preview data is returned, and no rides are created" $LINENO
[ "$UNAUTH_STATUS" = "401" ] || [ "$UNAUTH_STATUS" = "403" ] || cv_fail "expected 401 or 403 for anonymous upload, got $UNAUTH_STATUS" $LINENO

if [ -n "$UNAUTH_BODY" ]; then
  if printf '%s' "$UNAUTH_BODY" | jq -e 'has("importJobId") or has("totalRows") or has("validRows") or has("rows")' >/dev/null 2>&1; then
    cv_fail "expected no preview data in response, got: $UNAUTH_BODY" $LINENO
  fi
fi

cv_http GET "/api/rides/history?page=1&pageSize=50" "" 200 "${AUTH[@]}"
FINAL_COUNT="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rides | length')"
[ "$FINAL_COUNT" = "$INITIAL_COUNT" ] || cv_fail "expected ride count to remain $INITIAL_COUNT, got $FINAL_COUNT" $LINENO

# Cleanup
cv_step Cleanup "clean up any created rides" $LINENO
if [ -n "${RIDER_ID:-}" ]; then
  cv_http GET "/api/rides/history?page=1&pageSize=50" "${AUTH[@]}"
  CREATED_RIDE_IDS="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rides[]?.rideId' 2>/dev/null | tr '\n' ' ' || true)"
  for rid in $CREATED_RIDE_IDS; do
    cv_http DELETE "/api/rides/${rid}" "${AUTH[@]}"
  done
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_22670402_3"
