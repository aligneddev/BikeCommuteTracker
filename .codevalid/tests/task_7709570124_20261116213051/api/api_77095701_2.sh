#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_77095701_2"
SUFFIX="$(date +%s%N)"
RIDER_NAME="cv-dup2-${SUFFIX}"
RIDER_PIN="5821"
RIDE_DATE="2025-06-10"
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
cv_step Given "Rider has an existing ride on ${RIDE_DATE} (10 miles, Temp 50) and a CSV row with same date and miles and empty Temp" $LINENO
cv_prereq "Sign up a unique rider" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 201
USER_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')
[ -n "$USER_ID" ] || cv_fail "expected userId from signup got: ${CV_HTTP_BODY}" $LINENO

cv_prereq "Record the existing ride" $LINENO
record_ride "{\"rideDateTimeLocal\":\"${RIDE_DATE}T08:00:00\",\"miles\":10,\"rideMinutes\":40,\"temperature\":50,\"note\":\"existing ride ${SUFFIX}\"}"
EXISTING_RIDE_ID="${CREATED_RIDE_IDS[0]}"

CSV=$(printf 'Date,Miles,Time,Temp,Tags,Notes\n%s,10,40,,commute,empty temp row %s\n' "$RIDE_DATE" "$SUFFIX")
CSV_B64=$(printf '%s' "$CSV" | base64 | tr -d '\n')

# When
cv_step When "Upload the CSV with empty Temp for preview" $LINENO
cv_http POST /api/imports/preview "{\"fileName\":\"rides-${SUFFIX}.csv\",\"contentBase64\":\"${CSV_B64}\"}" 200 -H "X-User-Id: ${USER_ID}"
PREVIEW_BODY="$CV_HTTP_BODY"
JOB_ID=$(printf '%s' "$PREVIEW_BODY" | jq -r '.importJobId // empty')

# Then
cv_step Then "The row is flagged as a duplicate, import pauses for resolution, and starting without resolution is rejected" $LINENO
[ -n "$JOB_ID" ] || cv_fail "expected importJobId in preview got: ${PREVIEW_BODY}" $LINENO
REQ_RES=$(printf '%s' "$PREVIEW_BODY" | jq -r '.requiresDuplicateResolution')
DUP_ROWS=$(printf '%s' "$PREVIEW_BODY" | jq -r '.duplicateRows')
[ "$REQ_RES" = "true" ] || cv_fail "expected requiresDuplicateResolution true got ${REQ_RES}" $LINENO
[ "$DUP_ROWS" = "1" ] || cv_fail "expected duplicateRows 1 got ${DUP_ROWS}" $LINENO

MATCH_COUNT=$(printf '%s' "$PREVIEW_BODY" | jq '([.rows[] | select(.duplicateMatches != null) | .duplicateMatches[]] | length) // 0')
[ "$MATCH_COUNT" -ge 1 ] || cv_fail "expected at least 1 duplicate match on preview rows got ${MATCH_COUNT}" $LINENO
MATCHED_ID=$(printf '%s' "$PREVIEW_BODY" | jq -r '.rows[0].duplicateMatches[0].existingRideId // empty')
[ "$MATCHED_ID" = "$EXISTING_RIDE_ID" ] || cv_fail "expected duplicate match to reference existing ride ${EXISTING_RIDE_ID} got ${MATCHED_ID}" $LINENO

# Import pauses in awaiting-confirmation state
cv_http GET "/api/imports/${JOB_ID}/status" 200 -H "X-User-Id: ${USER_ID}"
STATUS=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.status')
[ "$STATUS" = "awaiting-confirmation" ] || cv_fail "expected import status awaiting-confirmation got ${STATUS}" $LINENO

# Row is not imported until resolved: starting without resolution fails
cv_http POST /api/imports/start "{\"importJobId\":${JOB_ID},\"overrideAllDuplicates\":false,\"resolutions\":[]}" -H "X-User-Id: ${USER_ID}"
case "$CV_HTTP_STATUS" in
  4*) ;; # 400 Bad Request expected
  *) cv_fail "expected start without resolution to fail with 4xx got ${CV_HTTP_STATUS}" $LINENO ;;
esac

# Ride history still contains only the single existing ride
cv_http GET "/api/rides/history?page=1&pageSize=50" 200 -H "X-User-Id: ${USER_ID}"
TOTAL_RIDES=$(printf '%s' "$CV_HTTP_BODY" | jq '.rides | length')
[ "$TOTAL_RIDES" = "1" ] || cv_fail "expected only 1 ride in history got ${TOTAL_RIDES}" $LINENO

# Cleanup
cv_step Cleanup "Cancel previewed import job and delete created rides" $LINENO
if [ -n "${JOB_ID:-}" ]; then
  cv_http POST "/api/imports/${JOB_ID}/cancel" -H "X-User-Id: ${USER_ID}" || true
fi
for id in "${CREATED_RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/${id}" -H "X-User-Id: ${USER_ID}" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_77095701_2"
