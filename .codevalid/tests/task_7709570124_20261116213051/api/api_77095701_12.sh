#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_77095701_12"
SUFFIX="$(date +%s%N)"
RIDER_NAME="cv-dup12-${SUFFIX}"
RIDER_PIN="8251"
RIDE_DATE="2025-09-01"
OTHER_DATE="2025-09-02"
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
cv_step Given "Rider has an existing ride on ${RIDE_DATE} and a CSV containing duplicate and non-duplicate rows" $LINENO
cv_prereq "Sign up a unique rider" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 201
USER_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')
[ -n "$USER_ID" ] || cv_fail "expected userId from signup got: ${CV_HTTP_BODY}" $LINENO

cv_prereq "Record the existing ride" $LINENO
record_ride "{\"rideDateTimeLocal\":\"${RIDE_DATE}T08:00:00\",\"miles\":10,\"rideMinutes\":40,\"temperature\":70,\"note\":\"existing ride ${SUFFIX}\"}"
EXISTING_RIDE_ID="${CREATED_RIDE_IDS[0]}"

CSV=$(printf 'Date,Miles,Time,Temp,Tags,Notes\n%s,10,40,70,commute,override dup %s\n%s,15,50,75,commute,override second %s\n' \
  "$RIDE_DATE" "$SUFFIX" "$OTHER_DATE" "$SUFFIX")
CSV_B64=$(printf '%s' "$CSV" | base64 | tr -d '\n')

cv_prereq "Upload the CSV for preview" $LINENO
cv_http POST /api/imports/preview "{\"fileName\":\"rides-${SUFFIX}.csv\",\"contentBase64\":\"${CSV_B64}\"}" 200 -H "X-User-Id: ${USER_ID}"
PREVIEW_BODY="$CV_HTTP_BODY"
JOB_ID=$(printf '%s' "$PREVIEW_BODY" | jq -r '.importJobId // empty')
[ -n "$JOB_ID" ] || cv_fail "expected importJobId in preview got: ${PREVIEW_BODY}" $LINENO

# When
cv_step When "Rider selects Override All Duplicates before starting the import (no per-row resolutions)" $LINENO
cv_http POST /api/imports/start "{\"importJobId\":${JOB_ID},\"overrideAllDuplicates\":true,\"resolutions\":[]}" 202 -H "X-User-Id: ${USER_ID}"

# Then
cv_step Then "All duplicate checks are bypassed, every row is imported as a new ride alongside existing rides" $LINENO
STATUS=""
for _ in $(seq 1 40); do
  cv_http GET "/api/imports/${JOB_ID}/status" 200 -H "X-User-Id: ${USER_ID}"
  STATUS=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.status')
  case "$STATUS" in completed|failed|cancelled) break ;; esac
  sleep 0.5
done
[ "$STATUS" = "completed" ] || cv_fail "expected import status completed got ${STATUS}" $LINENO

TOTAL_ROWS=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.totalRows')
IMPORTED_ROWS=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.importedRows')
SKIPPED_ROWS=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.skippedRows')
FAILED_ROWS=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.failedRows')

[ "$TOTAL_ROWS" = "2" ] || cv_fail "expected totalRows 2 got ${TOTAL_ROWS}" $LINENO
[ "$IMPORTED_ROWS" = "2" ] || cv_fail "expected importedRows 2 got ${IMPORTED_ROWS}" $LINENO
[ "$SKIPPED_ROWS" = "0" ] || cv_fail "expected skippedRows 0 got ${SKIPPED_ROWS}" $LINENO
[ "$FAILED_ROWS" = "0" ] || cv_fail "expected failedRows 0 got ${FAILED_ROWS}" $LINENO

cv_http GET "/api/rides/history?page=1&pageSize=50" 200 -H "X-User-Id: ${USER_ID}"
HISTORY="$CV_HTTP_BODY"
TOTAL_RIDES=$(printf '%s' "$HISTORY" | jq '.rides | length')
[ "$TOTAL_RIDES" = "3" ] || cv_fail "expected 3 rides in history (1 existing + 2 imported as new) got ${TOTAL_RIDES}" $LINENO

# Existing ride unchanged
EXISTING_NOTE=$(printf '%s' "$HISTORY" | jq -r --argjson id "$EXISTING_RIDE_ID" '.rides[] | select(.rideId == $id) | .note')
[ "$EXISTING_NOTE" = "existing ride ${SUFFIX}" ] || cv_fail "expected existing ride note 'existing ride ${SUFFIX}' got '${EXISTING_NOTE}'" $LINENO

# Both rows imported as new rides
HAS_OVERRIDE_DUP=$(printf '%s' "$HISTORY" | jq --arg n "override dup ${SUFFIX}" '[.rides[] | select(.note == $n)] | length')
[ "$HAS_OVERRIDE_DUP" = "1" ] || cv_fail "expected 1 ride for override dup row got ${HAS_OVERRIDE_DUP}" $LINENO

HAS_OVERRIDE_SECOND=$(printf '%s' "$HISTORY" | jq --arg n "override second ${SUFFIX}" '[.rides[] | select(.note == $n)] | length')
[ "$HAS_OVERRIDE_SECOND" = "1" ] || cv_fail "expected 1 ride for override second row got ${HAS_OVERRIDE_SECOND}" $LINENO

# Cleanup
cv_step Cleanup "Delete all rides created by this script" $LINENO
cv_http GET "/api/rides/history?page=1&pageSize=50" 200 -H "X-User-Id: ${USER_ID}"
for id in $(printf '%s' "$CV_HTTP_BODY" | jq -r '.rides[].rideId'); do
  cv_http DELETE "/api/rides/${id}" -H "X-User-Id: ${USER_ID}" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_77095701_12"
