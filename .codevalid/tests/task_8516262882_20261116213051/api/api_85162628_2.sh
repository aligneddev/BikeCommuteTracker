#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="cvdup${SUFFIX: -10}"
RIDER_PIN="7812"
CASE_ID="api_85162628_2"
ROW_COUNT_1=15
ROW_COUNT_2=5

auth() { printf 'X-User-Id: %s' "$RIDER_ID"; }

# Given
cv_step Given "a rider with a first import actively processing and a second import awaiting confirmation" $LINENO
cv_prereq "sign up rider $RIDER_NAME" $LINENO
cv_http POST /api/users/signup "{\"name\":\"$RIDER_NAME\",\"pin\":\"$RIDER_PIN\"}" 201
RIDER_ID=$(jq -r '.userId // empty' <<<"$CV_HTTP_BODY")
[ -n "$RIDER_ID" ] || cv_fail "expected userId from signup got $CV_HTTP_BODY" $LINENO

# Prepare first CSV with 15 rows so processing takes long enough to test concurrent start
CSV1="Date,Miles,Time,Temp,Tags,Notes"
for i in $(seq 1 "$ROW_COUNT_1"); do
  CSV1+=$'\n'"2024-03-03,5.0,$(( 20 + i )),60,commute,job1 row $i $SUFFIX"
done
CSV1_B64=$(printf '%s' "$CSV1" | base64 | tr -d '\n')

cv_prereq "preview first CSV import with $ROW_COUNT_1 rows" $LINENO
cv_http POST /api/imports/preview "{\"fileName\":\"rides1-$SUFFIX.csv\",\"contentBase64\":\"$CSV1_B64\"}" 200 -H "$(auth)"
JOB_1_ID=$(jq -r '.importJobId // empty' <<<"$CV_HTTP_BODY")
VALID_1=$(jq -r '.validRows // empty' <<<"$CV_HTTP_BODY")
[ -n "$JOB_1_ID" ] || cv_fail "expected importJobId for first import got $CV_HTTP_BODY" $LINENO
[ "$VALID_1" = "$ROW_COUNT_1" ] || cv_fail "expected $ROW_COUNT_1 valid rows for first import got $VALID_1" $LINENO

# Prepare second CSV with 5 rows
CSV2="Date,Miles,Time,Temp,Tags,Notes"
for i in $(seq 1 "$ROW_COUNT_2"); do
  CSV2+=$'\n'"2024-04-04,6.0,$(( 25 + i )),65,commute,job2 row $i $SUFFIX"
done
CSV2_B64=$(printf '%s' "$CSV2" | base64 | tr -d '\n')

cv_prereq "preview second CSV import with $ROW_COUNT_2 rows" $LINENO
cv_http POST /api/imports/preview "{\"fileName\":\"rides2-$SUFFIX.csv\",\"contentBase64\":\"$CSV2_B64\"}" 200 -H "$(auth)"
JOB_2_ID=$(jq -r '.importJobId // empty' <<<"$CV_HTTP_BODY")
VALID_2=$(jq -r '.validRows // empty' <<<"$CV_HTTP_BODY")
[ -n "$JOB_2_ID" ] || cv_fail "expected importJobId for second import got $CV_HTTP_BODY" $LINENO
[ "$VALID_2" = "$ROW_COUNT_2" ] || cv_fail "expected $ROW_COUNT_2 valid rows for second import got $VALID_2" $LINENO

cv_prereq "start first import job" $LINENO
cv_http POST /api/imports/start "{\"importJobId\":$JOB_1_ID,\"overrideAllDuplicates\":false,\"resolutions\":[]}" 202 -H "$(auth)"
START_1_STATUS=$(jq -r '.status // empty' <<<"$CV_HTTP_BODY")
[ "$START_1_STATUS" = "processing" ] || cv_fail "expected first job status processing got $START_1_STATUS ($CV_HTTP_BODY)" $LINENO

# Verify first import job is actively processing
cv_http GET "/api/imports/$JOB_1_ID/status" 200 -H "$(auth)"
JOB_1_CURRENT_STATUS=$(jq -r '.status // empty' <<<"$CV_HTTP_BODY")
[ "$JOB_1_CURRENT_STATUS" = "processing" ] || cv_fail "expected first job to be actively processing got $JOB_1_CURRENT_STATUS" $LINENO

# When
cv_step When "the rider tries to start the second import while the first is processing" $LINENO
cv_http POST /api/imports/start "{\"importJobId\":$JOB_2_ID,\"overrideAllDuplicates\":false,\"resolutions\":[]}" -H "$(auth)"
SECOND_START_STATUS=$CV_HTTP_STATUS
SECOND_START_BODY=$CV_HTTP_BODY

# Then
cv_step Then "the second import is rejected with 'An import is already in progress.' and only the first import's rides are created" $LINENO
[ "$SECOND_START_STATUS" = "409" ] || cv_fail "expected 409 Conflict for concurrent import start got $SECOND_START_STATUS ($SECOND_START_BODY)" $LINENO

ERROR_CODE=$(jq -r '.code // empty' <<<"$SECOND_START_BODY")
ERROR_MSG=$(jq -r '.message // empty' <<<"$SECOND_START_BODY")
[ "$ERROR_CODE" = "CONFLICT" ] || cv_fail "expected error code CONFLICT got '$ERROR_CODE' ($SECOND_START_BODY)" $LINENO
[ "$ERROR_MSG" = "An import is already in progress." ] || cv_fail "expected error message 'An import is already in progress.' got '$ERROR_MSG' ($SECOND_START_BODY)" $LINENO

# Verify the second job was not started and remained awaiting-confirmation
cv_http GET "/api/imports/$JOB_2_ID/status" 200 -H "$(auth)"
JOB_2_STATUS=$(jq -r '.status // empty' <<<"$CV_HTTP_BODY")
[ "$JOB_2_STATUS" = "awaiting-confirmation" ] || cv_fail "expected second job to remain awaiting-confirmation got $JOB_2_STATUS ($CV_HTTP_BODY)" $LINENO

# Wait for the first import job to complete
FINAL_STATUS=""
for _ in $(seq 1 30); do
  cv_http GET "/api/imports/$JOB_1_ID/status" 200 -H "$(auth)"
  FINAL_STATUS=$(jq -r '.status // empty' <<<"$CV_HTTP_BODY")
  case "$FINAL_STATUS" in
    processing) sleep 1 ;;
    *) break ;;
  esac
done
[ "$FINAL_STATUS" = "completed" ] || cv_fail "expected first import job to reach completed got $FINAL_STATUS ($CV_HTTP_BODY)" $LINENO

IMPORTED_COUNT=$(jq -r '.importedRows // 0' <<<"$CV_HTTP_BODY")
[ "$IMPORTED_COUNT" = "$ROW_COUNT_1" ] || cv_fail "expected $ROW_COUNT_1 imported rows for first job got $IMPORTED_COUNT" $LINENO

# Verify that only the first import's rides exist in history
cv_http GET "/api/rides/history?page=1&pageSize=100" 200 -H "$(auth)"
JOB_1_RIDES=$(jq --arg suff "$SUFFIX" '[.rides[] | select((.note // "") | contains("job1") and contains($suff))] | length' <<<"$CV_HTTP_BODY")
JOB_2_RIDES=$(jq --arg suff "$SUFFIX" '[.rides[] | select((.note // "") | contains("job2") and contains($suff))] | length' <<<"$CV_HTTP_BODY")
TOTAL_RIDES=$(jq --arg suff "$SUFFIX" '[.rides[] | select((.note // "") | contains($suff))] | length' <<<"$CV_HTTP_BODY")

[ "$JOB_1_RIDES" = "$ROW_COUNT_1" ] || cv_fail "expected $ROW_COUNT_1 rides from first import got $JOB_1_RIDES ($CV_HTTP_BODY)" $LINENO
[ "$JOB_2_RIDES" = "0" ] || cv_fail "expected 0 rides from second import got $JOB_2_RIDES ($CV_HTTP_BODY)" $LINENO
[ "$TOTAL_RIDES" = "$ROW_COUNT_1" ] || cv_fail "expected exactly $ROW_COUNT_1 rides created in total got $TOTAL_RIDES ($CV_HTTP_BODY)" $LINENO

# Cleanup
cv_step Cleanup "delete imported rides" $LINENO
cv_http GET "/api/rides/history?page=1&pageSize=100" -H "$(auth)"
if [ "$CV_HTTP_STATUS" = "200" ]; then
  for rid in $(jq -r '.rides[].rideId' <<<"$CV_HTTP_BODY"); do
    cv_http DELETE "/api/rides/$rid" -H "$(auth)" || true
  done
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_85162628_2"
