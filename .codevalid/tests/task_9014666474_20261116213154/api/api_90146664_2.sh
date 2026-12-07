#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case: api_90146664_2 - Uploaded CSV file is parsed like pasted text
BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_90146664_2"
SUFFIX="$(date +%s%N)"
JOB_ID=""

auth() { printf 'X-User-Id: %s' "$RIDER_ID"; }

# Expected distribution computed from the specification:
# list Mon-Fri dates of May 2025, stride = max(1, floor(count/days)), pick weekdays[i*stride-1].
expected_dates() {
  local year=$1 month=$2 days=$3 d dow count stride i
  local -a wd=()
  for d in $(seq 1 31); do
    local ds; ds=$(printf '%04d-%02d-%02d' "$year" "$month" "$d")
    if ! date -d "$ds" +%F >/dev/null 2>&1; then break; fi
    [ "$(date -d "$ds" +%m)" = "$(printf '%02d' "$month")" ] || break
    dow=$(date -d "$ds" +%u)
    if [ "$dow" -le 5 ]; then wd+=("$ds"); fi
  done
  count=${#wd[@]}
  stride=$(( count / days )); [ "$stride" -lt 1 ] && stride=1
  for i in $(seq 1 "$days"); do echo "${wd[$(( i * stride - 1 ))]}"; done
}

# Given
cv_step Given "Sign up a rider and prepare a CSV file under 5 MB with Month, Miles and Days columns" $LINENO
cv_prereq "Create rider" $LINENO
cv_http POST /api/users/signup "{\"name\":\"CsvRider-${SUFFIX}\",\"pin\":\"1234\"}" 201
RIDER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')"
if [ -z "$RIDER_ID" ] || [ "$RIDER_ID" = "null" ]; then
  cv_fail "expected userId from signup got '$CV_HTTP_BODY'" $LINENO
fi

CSV_CONTENT="$(printf 'Month,Miles,Days\nMay,96,8\n')"
CONTENT_B64="$(printf '%s\n' "$CSV_CONTENT" | base64 | tr -d '\n')"
FILE_NAME="monthly-summary-${SUFFIX}.csv"
START_YEAR=2025

mapfile -t EXPECTED_DATES < <(expected_dates "$START_YEAR" 5 8)

# When
cv_step When "Upload the CSV file and preview the monthly summary import for year 2025" $LINENO
cv_http POST /api/monthly-imports/preview "{\"fileName\":\"${FILE_NAME}\",\"contentBase64\":\"${CONTENT_B64}\",\"startYear\":${START_YEAR}}" 200 -H "$(auth)"
PREVIEW="$CV_HTTP_BODY"
JOB_ID="$(printf '%s' "$PREVIEW" | jq -r '.importJobId // empty')"

# Then
cv_step Then "Preview shows generated rides for each month matching the equivalent pasted text" $LINENO
[ -n "$JOB_ID" ] || cv_fail "expected importJobId in preview got '$PREVIEW'" $LINENO

PV_WARNING="$(printf '%s' "$PREVIEW" | jq -r '.headerDetectionWarning')"
[ "$PV_WARNING" = "false" ] || cv_fail "expected headerDetectionWarning false got $PV_WARNING" $LINENO

PV_VALID_ROWS="$(printf '%s' "$PREVIEW" | jq -r '.validMonthRows')"
[ "$PV_VALID_ROWS" = "1" ] || cv_fail "expected 1 valid month row got $PV_VALID_ROWS" $LINENO

PV_INVALID_ROWS="$(printf '%s' "$PREVIEW" | jq -r '.invalidMonthRows')"
[ "$PV_INVALID_ROWS" = "0" ] || cv_fail "expected 0 invalid month rows got $PV_INVALID_ROWS" $LINENO

PV_TOTAL_RIDES="$(printf '%s' "$PREVIEW" | jq -r '.totalGeneratedRides')"
[ "$PV_TOTAL_RIDES" = "8" ] || cv_fail "expected 8 totalGeneratedRides got $PV_TOTAL_RIDES" $LINENO

PV_RIDES_COUNT="$(printf '%s' "$PREVIEW" | jq '[.monthRows[].generatedRides[]] | length')"
[ "$PV_RIDES_COUNT" = "8" ] || cv_fail "expected 8 previewed generated rides got $PV_RIDES_COUNT" $LINENO

mapfile -t PV_DATES < <(printf '%s' "$PREVIEW" | jq -r '[.monthRows[].generatedRides[].date] | sort | .[]')
[ "${PV_DATES[*]}" = "${EXPECTED_DATES[*]}" ] || cv_fail "expected preview dates '${EXPECTED_DATES[*]}' got '${PV_DATES[*]}'" $LINENO

PV_SUM="$(printf '%s' "$PREVIEW" | jq '[.monthRows[].generatedRides[].miles] | add * 100 | round')"
[ "$PV_SUM" = "9600" ] || cv_fail "expected preview miles to total 96 got $PV_SUM/100" $LINENO

PV_PER="$(printf '%s' "$PREVIEW" | jq -c '[.monthRows[].generatedRides[].miles] | unique')"
[ "$PV_PER" = "[12]" ] || cv_fail "expected each previewed ride to be 12 miles got $PV_PER" $LINENO

# Cleanup
cv_step Cleanup "Cancel the import job if one was created" $LINENO
if [ -n "$JOB_ID" ]; then
  cv_http POST "/api/monthly-imports/${JOB_ID}/cancel" -H "$(auth)" || true
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_90146664_2"
