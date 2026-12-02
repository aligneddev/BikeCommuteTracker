#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="cvcancel${SUFFIX: -10}"
RIDER_PIN="6319"
CASE_ID="api_85162628_8"

auth() { printf 'X-User-Id: %s' "$RIDER_ID"; }

# Given
cv_step Given "a rider with an import job of 20 rows actively processing" $LINENO
cv_prereq "sign up rider $RIDER_NAME" $LINENO
cv_http POST /api/users/signup "{\"name\":\"$RIDER_NAME\",\"pin\":\"$RIDER_PIN\"}" 201
RIDER_ID=$(jq -r '.userId' <<<"$CV_HTTP_BODY")
[ -n "$RIDER_ID" ] && [ "$RIDER_ID" != "null" ] || cv_fail "expected userId from signup got $CV_HTTP_BODY" $LINENO

CSV="Date,Miles,Time,Temp,Tags,Notes"
for i in $(seq 1 20); do
  CSV+=$'\n'"2024-03-03,5.0,$(( 20 + i )),60,commute,cancel row $i $SUFFIX"
done
CSV_B64=$(printf '%s' "$CSV" | base64 | tr -d '\n')

cv_prereq "preview CSV import with 20 rows" $LINENO
cv_http POST /api/imports/preview "{\"fileName\":\"rides-$SUFFIX.csv\",\"contentBase64\":\"$CSV_B64\"}" 200 -H "$(auth)"
JOB_ID=$(jq -r '.importJobId' <<<"$CV_HTTP_BODY")
VALID_ROWS=$(jq -r '.validRows' <<<"$CV_HTTP_BODY")
[ "$VALID_ROWS" = "20" ] || cv_fail "expected 20 valid rows in preview got $VALID_ROWS" $LINENO

cv_prereq "start the import job" $LINENO
cv_http POST /api/imports/start "{\"importJobId\":$JOB_ID,\"overrideAllDuplicates\":false,\"resolutions\":[]}" 202 -H "$(auth)"

# Wait until at least 1 row has finished importing so import is partway through
cv_prereq "wait for import to be actively processing with at least 1 imported row" $LINENO
for _ in $(seq 1 50); do
  cv_http GET "/api/imports/$JOB_ID/status" 200 -H "$(auth)"
  IMPORTED=$(jq -r '.importedRows // 0' <<<"$CV_HTTP_BODY")
  if [ "$IMPORTED" -ge 1 ]; then
    break
  fi
  sleep 0.05
done
[ "$IMPORTED" -ge 1 ] || cv_fail "expected at least 1 row imported before cancelling" $LINENO

# When
cv_step When "the rider chooses Cancel Import" $LINENO
cv_http POST "/api/imports/$JOB_ID/cancel" "" 200 -H "$(auth)"
CANCEL_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "the import stops, status is cancelled, and imported rides are kept without rollback" $LINENO
CANCEL_STATUS=$(jq -r '.status' <<<"$CANCEL_BODY")
[ "$CANCEL_STATUS" = "cancelled" ] || cv_fail "expected cancel status cancelled got $CANCEL_STATUS ($CANCEL_BODY)" $LINENO

# Let background processor settle
for _ in $(seq 1 15); do
  cv_http GET "/api/imports/$JOB_ID/status" 200 -H "$(auth)"
  STATUS=$(jq -r '.status' <<<"$CV_HTTP_BODY")
  [ "$STATUS" = "cancelled" ] || cv_fail "expected status cancelled got $STATUS ($CV_HTTP_BODY)" $LINENO
  sleep 0.1
done

FINAL_IMPORTED=$(jq -r '.importedRows' <<<"$CV_HTTP_BODY")
FINAL_TOTAL=$(jq -r '.totalRows' <<<"$CV_HTTP_BODY")
[ "$FINAL_TOTAL" = "20" ] || cv_fail "expected totalRows 20 got $FINAL_TOTAL ($CV_HTTP_BODY)" $LINENO
[ "$FINAL_IMPORTED" -ge 1 ] || cv_fail "expected at least 1 row imported before cancel got $FINAL_IMPORTED" $LINENO
[ "$FINAL_IMPORTED" -lt 20 ] || cv_fail "expected cancel to prevent all rows from importing got $FINAL_IMPORTED" $LINENO

# Check rides history: imported rides remain and are not rolled back
cv_http GET "/api/rides/history?page=1&pageSize=100" 200 -H "$(auth)"
KEPT_RIDES=$(jq --arg suff "$SUFFIX" '[.rides[] | select((.note // "") | contains($suff))] | length' <<<"$CV_HTTP_BODY")
[ "$KEPT_RIDES" = "$FINAL_IMPORTED" ] || cv_fail "expected $FINAL_IMPORTED rides kept in history got $KEPT_RIDES ($CV_HTTP_BODY)" $LINENO

# Ensure no additional rows are imported after cancellation
sleep 0.5
cv_http GET "/api/rides/history?page=1&pageSize=100" 200 -H "$(auth)"
AFTER_RIDES=$(jq --arg suff "$SUFFIX" '[.rides[] | select((.note // "") | contains($suff))] | length' <<<"$CV_HTTP_BODY")
[ "$AFTER_RIDES" = "$FINAL_IMPORTED" ] || cv_fail "expected ride count to stay $FINAL_IMPORTED got $AFTER_RIDES ($CV_HTTP_BODY)" $LINENO

# Cleanup
cv_step Cleanup "delete kept imported rides" $LINENO
cv_http GET "/api/rides/history?page=1&pageSize=100" -H "$(auth)"
if [ "$CV_HTTP_STATUS" = "200" ]; then
  for rid in $(jq -r '.rides[].rideId' <<<"$CV_HTTP_BODY"); do
    cv_http DELETE "/api/rides/$rid" -H "$(auth)" || true
  done
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_85162628_8"
