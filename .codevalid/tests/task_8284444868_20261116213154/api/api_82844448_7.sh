#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_82844448_7"
SUFFIX="$(date +%s%N)"
RIDER_NAME="mi-override-${SUFFIX}"
RIDER_PIN="4821"
CREATED_RIDE_IDS=()

auth() { printf 'X-User-Id: %s' "$RIDER_ID"; }

# Given
cv_step Given "register a rider with multiple colliding rides and preview monthly import" $LINENO
cv_prereq "sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 201
RIDER_ID=$(jq -r '.userId' <<<"$CV_HTTP_BODY")
[ -n "$RIDER_ID" ] && [ "$RIDER_ID" != "null" ] || cv_fail "expected userId from signup got '${RIDER_ID}'" $LINENO

cv_prereq "record existing ride on 2025-05-02 with 15.0 miles" $LINENO
cv_http POST /api/rides/ '{"rideDateTimeLocal":"2025-05-02T08:00:00","miles":15.0}' 201 -H "$(auth)"
RIDE1_ID=$(jq -r '.rideId' <<<"$CV_HTTP_BODY")
[ -n "$RIDE1_ID" ] && [ "$RIDE1_ID" != "null" ] || cv_fail "expected rideId from manual ride 1 got '${RIDE1_ID}'" $LINENO
CREATED_RIDE_IDS+=("$RIDE1_ID")

cv_prereq "record existing ride on 2025-05-06 with 20.0 miles" $LINENO
cv_http POST /api/rides/ '{"rideDateTimeLocal":"2025-05-06T08:00:00","miles":20.0}' 201 -H "$(auth)"
RIDE2_ID=$(jq -r '.rideId' <<<"$CV_HTTP_BODY")
[ -n "$RIDE2_ID" ] && [ "$RIDE2_ID" != "null" ] || cv_fail "expected rideId from manual ride 2 got '${RIDE2_ID}'" $LINENO
CREATED_RIDE_IDS+=("$RIDE2_ID")

CONTENT_B64=$(printf 'Month\tMiles\tDays\nMay\t96\t8\n' | base64 | tr -d '\n')

cv_prereq "preview monthly summary import for May 2025" $LINENO
cv_http POST /api/monthly-imports/preview "{\"fileName\":\"may-${SUFFIX}.txt\",\"contentBase64\":\"${CONTENT_B64}\",\"startYear\":2025}" 200 -H "$(auth)"
PREVIEW_BODY="$CV_HTTP_BODY"
JOB_ID=$(jq -r '.importJobId' <<<"$PREVIEW_BODY")
[ -n "$JOB_ID" ] && [ "$JOB_ID" != "null" ] || cv_fail "expected importJobId from preview got '${JOB_ID}'" $LINENO

DUP_COUNT=$(jq -r '.duplicateRides' <<<"$PREVIEW_BODY")
[ "$DUP_COUNT" -ge 2 ] || cv_fail "expected at least 2 duplicate rides in preview got ${DUP_COUNT}" $LINENO

# When
cv_step When "choose Override All Duplicates and confirm import" $LINENO
cv_http POST /api/monthly-imports/start "{\"importJobId\":${JOB_ID},\"overrideAllDuplicates\":true,\"resolutions\":[]}" 202 -H "$(auth)"

# Then
cv_step Then "every colliding date's existing ride is replaced by its generated ride and each date has one ride" $LINENO
STATUS=""
for _ in $(seq 1 40); do
  cv_http GET "/api/monthly-imports/${JOB_ID}/status" 200 -H "$(auth)"
  STATUS=$(jq -r '.status' <<<"$CV_HTTP_BODY")
  case "$STATUS" in completed|failed|cancelled) break ;; esac
  sleep 0.5
done
[ "$STATUS" = "completed" ] || cv_fail "expected import status completed got ${STATUS}" $LINENO

cv_http GET "/api/rides/history?from=2025-05-02&to=2025-05-02&page=1&pageSize=10" 200 -H "$(auth)"
RIDE_COUNT1=$(jq '.rides | length' <<<"$CV_HTTP_BODY")
[ "$RIDE_COUNT1" = "1" ] || cv_fail "expected exactly 1 ride on 2025-05-02 got ${RIDE_COUNT1}" $LINENO

RIDE1_MILES=$(jq -r '.rides[0].miles' <<<"$CV_HTTP_BODY")
num_match1=$(jq -n --arg a "$RIDE1_MILES" --arg b "12.0" '($a|tonumber) == ($b|tonumber)')
[ "$num_match1" = "true" ] || cv_fail "expected ride on 2025-05-02 miles replaced with 12.0 got ${RIDE1_MILES}" $LINENO

cv_http GET "/api/rides/history?from=2025-05-06&to=2025-05-06&page=1&pageSize=10" 200 -H "$(auth)"
RIDE_COUNT2=$(jq '.rides | length' <<<"$CV_HTTP_BODY")
[ "$RIDE_COUNT2" = "1" ] || cv_fail "expected exactly 1 ride on 2025-05-06 got ${RIDE_COUNT2}" $LINENO

RIDE2_MILES=$(jq -r '.rides[0].miles' <<<"$CV_HTTP_BODY")
num_match2=$(jq -n --arg a "$RIDE2_MILES" --arg b "12.0" '($a|tonumber) == ($b|tonumber)')
[ "$num_match2" = "true" ] || cv_fail "expected ride on 2025-05-06 miles replaced with 12.0 got ${RIDE2_MILES}" $LINENO

cv_http GET "/api/rides/history?from=2025-05-01&to=2025-05-31&page=1&pageSize=200" 200 -H "$(auth)"
mapfile -t IMPORTED_IDS < <(jq -r '.rides[].rideId' <<<"$CV_HTTP_BODY")
CREATED_RIDE_IDS+=("${IMPORTED_IDS[@]}")

# Cleanup
cv_step Cleanup "delete rides created by this test" $LINENO
for id in "${CREATED_RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/${id}" -H "$(auth)" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_82844448_7"
