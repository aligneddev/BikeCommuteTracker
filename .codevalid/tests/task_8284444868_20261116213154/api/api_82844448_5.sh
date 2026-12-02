#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_82844448_5"
SUFFIX="$(date +%s%N)"
RIDER_NAME="mi-keep-${SUFFIX}"
RIDER_PIN="4821"
CREATED_RIDE_IDS=()

auth() { printf 'X-User-Id: %s' "$RIDER_ID"; }

# Given
cv_step Given "register a rider with an existing ride and preview monthly import with duplicate" $LINENO
cv_prereq "sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 201
RIDER_ID=$(jq -r '.userId' <<<"$CV_HTTP_BODY")
[ -n "$RIDER_ID" ] && [ "$RIDER_ID" != "null" ] || cv_fail "expected userId from signup got '${RIDER_ID}'" $LINENO

cv_prereq "record existing ride on 2025-05-02 with 15.0 miles" $LINENO
cv_http POST /api/rides/ '{"rideDateTimeLocal":"2025-05-02T08:00:00","miles":15.0}' 201 -H "$(auth)"
EXISTING_RIDE_ID=$(jq -r '.rideId' <<<"$CV_HTTP_BODY")
[ -n "$EXISTING_RIDE_ID" ] && [ "$EXISTING_RIDE_ID" != "null" ] || cv_fail "expected rideId from manual ride got '${EXISTING_RIDE_ID}'" $LINENO
CREATED_RIDE_IDS+=("$EXISTING_RIDE_ID")

CONTENT_B64=$(printf 'Month\tMiles\tDays\nMay\t96\t8\n' | base64 | tr -d '\n')

cv_prereq "preview monthly summary import for May 2025" $LINENO
cv_http POST /api/monthly-imports/preview "{\"fileName\":\"may-${SUFFIX}.txt\",\"contentBase64\":\"${CONTENT_B64}\",\"startYear\":2025}" 200 -H "$(auth)"
PREVIEW_BODY="$CV_HTTP_BODY"
JOB_ID=$(jq -r '.importJobId' <<<"$PREVIEW_BODY")
[ -n "$JOB_ID" ] && [ "$JOB_ID" != "null" ] || cv_fail "expected importJobId from preview got '${JOB_ID}'" $LINENO

DUP_COUNT=$(jq -r '.duplicateRides' <<<"$PREVIEW_BODY")
[ "$DUP_COUNT" = "1" ] || cv_fail "expected 1 duplicate ride in preview got ${DUP_COUNT}" $LINENO

DUP_ROW=$(jq -r '.monthRows[].generatedRides[] | select(.date == "2025-05-02") | .rideIndex' <<<"$PREVIEW_BODY")
[ -n "$DUP_ROW" ] && [ "$DUP_ROW" != "null" ] || cv_fail "expected duplicate rideIndex for 2025-05-02 got '${DUP_ROW}'" $LINENO

# When
cv_step When "choose Keep Existing for the flagged duplicate and confirm import" $LINENO
cv_http POST /api/monthly-imports/start "{\"importJobId\":${JOB_ID},\"overrideAllDuplicates\":false,\"resolutions\":[{\"rowNumber\":${DUP_ROW},\"action\":\"keep-existing\"}]}" 202 -H "$(auth)"

# Then
cv_step Then "existing ride miles stay unchanged, no second ride is created on that date, and import counts record as skipped" $LINENO
STATUS=""
for _ in $(seq 1 40); do
  cv_http GET "/api/monthly-imports/${JOB_ID}/status" 200 -H "$(auth)"
  STATUS=$(jq -r '.status' <<<"$CV_HTTP_BODY")
  case "$STATUS" in completed|failed|cancelled) break ;; esac
  sleep 0.5
done
[ "$STATUS" = "completed" ] || cv_fail "expected import status completed got ${STATUS}" $LINENO

SKIPPED=$(jq -r '.skippedRows' <<<"$CV_HTTP_BODY")
[ "$SKIPPED" = "1" ] || cv_fail "expected skippedRows 1 got ${SKIPPED}" $LINENO

cv_http GET "/api/rides/history?from=2025-05-02&to=2025-05-02&page=1&pageSize=10" 200 -H "$(auth)"
RIDE_COUNT=$(jq '.rides | length' <<<"$CV_HTTP_BODY")
[ "$RIDE_COUNT" = "1" ] || cv_fail "expected exactly 1 ride on 2025-05-02 got ${RIDE_COUNT}" $LINENO

RIDE_ID=$(jq -r '.rides[0].rideId' <<<"$CV_HTTP_BODY")
[ "$RIDE_ID" = "$EXISTING_RIDE_ID" ] || cv_fail "expected existing rideId ${EXISTING_RIDE_ID} got ${RIDE_ID}" $LINENO

RIDE_MILES=$(jq -r '.rides[0].miles' <<<"$CV_HTTP_BODY")
num_match=$(jq -n --arg a "$RIDE_MILES" --arg b "15.0" '($a|tonumber) == ($b|tonumber)')
[ "$num_match" = "true" ] || cv_fail "expected existing ride miles 15.0 unchanged got ${RIDE_MILES}" $LINENO

cv_http GET "/api/rides/history?from=2025-05-01&to=2025-05-31&page=1&pageSize=200" 200 -H "$(auth)"
mapfile -t IMPORTED_IDS < <(jq -r '.rides[].rideId' <<<"$CV_HTTP_BODY")
CREATED_RIDE_IDS+=("${IMPORTED_IDS[@]}")

# Cleanup
cv_step Cleanup "delete rides created by this test" $LINENO
for id in "${CREATED_RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/${id}" -H "$(auth)" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_82844448_5"
