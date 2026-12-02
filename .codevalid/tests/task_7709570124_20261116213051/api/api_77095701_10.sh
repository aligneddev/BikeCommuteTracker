#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_77095701_10"
SUFFIX="$(date +%s%N)"
RIDER_NAME="cv-dup10-${SUFFIX}"
RIDER_PIN="6428"
RIDE_DATE="2025-08-05"
OTHER_DATE="2025-08-06"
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
cv_step Given "Rider has an existing ride on ${RIDE_DATE} (10 miles, Temp 70) and a CSV with a replacement row and a second row" $LINENO
cv_prereq "Sign up a unique rider" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 201
USER_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')
[ -n "$USER_ID" ] || cv_fail "expected userId from signup got: ${CV_HTTP_BODY}" $LINENO

cv_prereq "Record the existing ride" $LINENO
record_ride "{\"rideDateTimeLocal\":\"${RIDE_DATE}T08:00:00\",\"miles\":10,\"rideMinutes\":40,\"temperature\":70,\"note\":\"original ride ${SUFFIX}\"}"
EXISTING_RIDE_ID="${CREATED_RIDE_IDS[0]}"

CSV=$(printf 'Date,Miles,Time,Temp,Tags,Notes\n%s,10,35,70,commute,replacement ride %s\n%s,12,45,68,commute,second ride %s\n' \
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
cv_step When "At duplicate prompt rider chooses Replace with Import for row 1 and starts the import" $LINENO
cv_http POST /api/imports/start "{\"importJobId\":${JOB_ID},\"overrideAllDuplicates\":false,\"resolutions\":[{\"rowNumber\":1,\"action\":\"replace-with-import\"}]}" 202 -H "X-User-Id: ${USER_ID}"

# Then
cv_step Then "Existing ride is superseded by the imported row values, no extra duplicate ride is added, and import continues" $LINENO
STATUS=""
for _ in $(seq 1 40); do
  cv_http GET "/api/imports/${JOB_ID}/status" 200 -H "X-User-Id: ${USER_ID}"
  STATUS=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.status')
  case "$STATUS" in completed|failed|cancelled) break ;; esac
  sleep 0.5
done
[ "$STATUS" = "completed" ] || cv_fail "expected import status completed got ${STATUS}" $LINENO

cv_http GET "/api/rides/history?page=1&pageSize=50" 200 -H "X-User-Id: ${USER_ID}"
HISTORY="$CV_HTTP_BODY"

# Duplicates on RIDE_DATE: exactly 1 ride must exist (existing ride superseded, no extra duplicate ride added)
RIDES_ON_DATE=$(printf '%s' "$HISTORY" | jq --arg d "$RIDE_DATE" '[.rides[] | select(.rideDateTimeLocal | startswith($d))]')
COUNT_ON_DATE=$(printf '%s' "$RIDES_ON_DATE" | jq 'length')
[ "$COUNT_ON_DATE" = "1" ] || cv_fail "expected exactly 1 ride on ${RIDE_DATE} (superseded without adding extra duplicate ride) got ${COUNT_ON_DATE}: ${RIDES_ON_DATE}" $LINENO

# The ride on RIDE_DATE should have the replaced values
REPLACED_NOTE=$(printf '%s' "$RIDES_ON_DATE" | jq -r '.[0].note')
[ "$REPLACED_NOTE" = "replacement ride ${SUFFIX}" ] || cv_fail "expected superseded ride note 'replacement ride ${SUFFIX}' got '${REPLACED_NOTE}'" $LINENO

# Remaining row on OTHER_DATE must be imported
COUNT_OTHER_DATE=$(printf '%s' "$HISTORY" | jq --arg d "$OTHER_DATE" '[.rides[] | select(.rideDateTimeLocal | startswith($d))] | length')
[ "$COUNT_OTHER_DATE" = "1" ] || cv_fail "expected 1 imported ride on ${OTHER_DATE} got ${COUNT_OTHER_DATE}" $LINENO

# Total rides in history must be 2 (1 superseded + 1 newly imported)
TOTAL_RIDES=$(printf '%s' "$HISTORY" | jq '.rides | length')
[ "$TOTAL_RIDES" = "2" ] || cv_fail "expected 2 total rides in history got ${TOTAL_RIDES}" $LINENO

# Cleanup
cv_step Cleanup "Delete all rides created by this script" $LINENO
cv_http GET "/api/rides/history?page=1&pageSize=50" 200 -H "X-User-Id: ${USER_ID}"
for id in $(printf '%s' "$CV_HTTP_BODY" | jq -r '.rides[].rideId'); do
  cv_http DELETE "/api/rides/${id}" -H "X-User-Id: ${USER_ID}" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_77095701_10"
