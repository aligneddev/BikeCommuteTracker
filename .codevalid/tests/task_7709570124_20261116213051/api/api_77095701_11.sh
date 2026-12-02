#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_77095701_11"
SUFFIX="$(date +%s%N)"
RIDER_NAME="cv-dup11-${SUFFIX}"
RIDER_PIN="7194"
RIDE_DATE="2025-08-10"
OTHER_DATE="2025-08-11"
CREATED_RIDE_IDS=()
JOB_ID=""

record_ride() { # $1=json body
  cv_http POST /api/rides/ "$1" 201 -H "X-User-Id: ${USER_ID}"
  local id
  id=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId // empty')
  [ -n "$id" ] || cv_fail "expected rideId from POST /api/rides got: ${CV_HTTP_BODY}" $LINENO
  CREATED_RIDE_IDS+=("$id")
}

# Given
cv_step Given "Rider has an existing ride on ${RIDE_DATE} and an uploaded CSV triggering duplicate prompt" $LINENO
cv_prereq "Sign up a unique rider" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 201
USER_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')
[ -n "$USER_ID" ] || cv_fail "expected userId from signup got: ${CV_HTTP_BODY}" $LINENO

cv_prereq "Record the existing ride" $LINENO
record_ride "{\"rideDateTimeLocal\":\"${RIDE_DATE}T08:00:00\",\"miles\":10,\"rideMinutes\":40,\"temperature\":70,\"note\":\"existing ride ${SUFFIX}\"}"
EXISTING_RIDE_ID="${CREATED_RIDE_IDS[0]}"

CSV=$(printf 'Date,Miles,Time,Temp,Tags,Notes\n%s,10,40,70,commute,dup row %s\n%s,14,45,72,commute,remaining row %s\n' \
  "$RIDE_DATE" "$SUFFIX" "$OTHER_DATE" "$SUFFIX")
CSV_B64=$(printf '%s' "$CSV" | base64 | tr -d '\n')

cv_prereq "Upload the CSV for preview" $LINENO
cv_http POST /api/imports/preview "{\"fileName\":\"rides-${SUFFIX}.csv\",\"contentBase64\":\"${CSV_B64}\"}" 200 -H "X-User-Id: ${USER_ID}"
PREVIEW_BODY="$CV_HTTP_BODY"
JOB_ID=$(printf '%s' "$PREVIEW_BODY" | jq -r '.importJobId // empty')
[ -n "$JOB_ID" ] || cv_fail "expected importJobId in preview got: ${PREVIEW_BODY}" $LINENO
REQ_RES=$(printf '%s' "$PREVIEW_BODY" | jq -r '.requiresDuplicateResolution')
[ "$REQ_RES" = "true" ] || cv_fail "expected requiresDuplicateResolution true got ${REQ_RES}" $LINENO

# When
cv_step When "At duplicate prompt rider chooses Cancel" $LINENO
cv_http POST "/api/imports/${JOB_ID}/cancel" "" 200 -H "X-User-Id: ${USER_ID}"

# Then
cv_step Then "Previewed job is discarded, remaining rows are not imported, job cannot be started, and clean new import can start" $LINENO
CANCEL_STATUS=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.status')
[ "$CANCEL_STATUS" = "cancelled" ] || cv_fail "expected cancel status cancelled got ${CANCEL_STATUS}" $LINENO

# Check status endpoint confirms job is cancelled and nothing was imported
cv_http GET "/api/imports/${JOB_ID}/status" 200 -H "X-User-Id: ${USER_ID}"
STATUS=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.status')
[ "$STATUS" = "cancelled" ] || cv_fail "expected status cancelled got ${STATUS}" $LINENO
IMPORTED_ROWS=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.importedRows')
[ "$IMPORTED_ROWS" = "0" ] || cv_fail "expected importedRows 0 got ${IMPORTED_ROWS}" $LINENO

# Discarded job cannot be started
cv_http POST /api/imports/start "{\"importJobId\":${JOB_ID},\"overrideAllDuplicates\":false,\"resolutions\":[]}" -H "X-User-Id: ${USER_ID}"
case "$CV_HTTP_STATUS" in
  4*) ;; # 400 Bad Request expected
  *) cv_fail "expected start on cancelled job to fail with 4xx got ${CV_HTTP_STATUS}" $LINENO ;;
esac

# Existing ride unchanged and no CSV rows imported in history
cv_http GET "/api/rides/history?page=1&pageSize=50" 200 -H "X-User-Id: ${USER_ID}"
TOTAL_RIDES=$(printf '%s' "$CV_HTTP_BODY" | jq '.rides | length')
[ "$TOTAL_RIDES" = "1" ] || cv_fail "expected only 1 ride in history got ${TOTAL_RIDES}" $LINENO
EXISTING_COUNT=$(printf '%s' "$CV_HTTP_BODY" | jq --argjson id "$EXISTING_RIDE_ID" '[.rides[] | select(.rideId == $id)] | length')
[ "$EXISTING_COUNT" = "1" ] || cv_fail "expected original existing ride to remain in history" $LINENO

# Clean state allows a new import to be uploaded
NEW_CSV=$(printf 'Date,Miles,Time,Temp,Tags,Notes\n2025-08-12,8,30,65,commute,clean import %s\n' "$SUFFIX")
NEW_CSV_B64=$(printf '%s' "$NEW_CSV" | base64 | tr -d '\n')
cv_http POST /api/imports/preview "{\"fileName\":\"clean-${SUFFIX}.csv\",\"contentBase64\":\"${NEW_CSV_B64}\"}" 200 -H "X-User-Id: ${USER_ID}"
NEW_JOB_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.importJobId // empty')
[ -n "$NEW_JOB_ID" ] || cv_fail "expected new importJobId got ${CV_HTTP_BODY}" $LINENO

# Cleanup
cv_step Cleanup "Delete all created rides and cancel new preview job" $LINENO
if [ -n "${NEW_JOB_ID:-}" ]; then
  cv_http POST "/api/imports/${NEW_JOB_ID}/cancel" -H "X-User-Id: ${USER_ID}" || true
fi
cv_http GET "/api/rides/history?page=1&pageSize=50" 200 -H "X-User-Id: ${USER_ID}"
for id in $(printf '%s' "$CV_HTTP_BODY" | jq -r '.rides[].rideId'); do
  cv_http DELETE "/api/rides/${id}" -H "X-User-Id: ${USER_ID}" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_77095701_11"
