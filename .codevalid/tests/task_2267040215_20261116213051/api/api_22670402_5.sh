#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case api_22670402_5: Non-CSV file is rejected.
# A rider uploads a file that is not a .csv, such as a .xlsx file.
# The file is rejected with 'Please upload a .csv file.' and no preview is shown.
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="NonCsvRider${SUFFIX: -10}"
RIDER_PIN="6219"

# Given
cv_step Given "a signed-up rider and a non-CSV file payload (.xlsx)" $LINENO
cv_prereq "sign up rider" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 201
RIDER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')"
[ -n "$RIDER_ID" ] && [ "$RIDER_ID" != "null" ] || cv_fail "expected userId from signup got '$RIDER_ID'" $LINENO
AUTH=(-H "X-User-Id: $RIDER_ID")

NON_CSV_CONTENT="PK\x03\x04DummyExcelBinaryContent"
NON_CSV_B64="$(printf '%s' "$NON_CSV_CONTENT" | base64 | tr -d '\n')"
UPLOAD_BODY="$(jq -nc --arg f "rides-${SUFFIX}.xlsx" --arg c "$NON_CSV_B64" '{fileName:$f,contentBase64:$c}')"

# When
cv_step When "the rider uploads a non-CSV file to the preview endpoint" $LINENO
cv_http POST /api/imports/preview "$UPLOAD_BODY" 400 "${AUTH[@]}"
ERROR_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "the file is rejected with 'Please upload a .csv file.' and no preview is shown" $LINENO
ERROR_MSG="$(printf '%s' "$ERROR_BODY" | jq -r '.message // empty')"
[ "$ERROR_MSG" = "Please upload a .csv file." ] || cv_fail "expected error message 'Please upload a .csv file.' got '$ERROR_MSG'" $LINENO

ERROR_CODE="$(printf '%s' "$ERROR_BODY" | jq -r '.code // empty')"
[ "$ERROR_CODE" = "VALIDATION_FAILED" ] || cv_fail "expected error code 'VALIDATION_FAILED' got '$ERROR_CODE'" $LINENO

if printf '%s' "$ERROR_BODY" | jq -e 'has("importJobId") or has("totalRows") or has("validRows") or has("rows")' >/dev/null 2>&1; then
  cv_fail "expected no preview in response got '$ERROR_BODY'" $LINENO
fi

# Cleanup
cv_step Cleanup "nothing to delete since non-CSV upload was rejected and no rides were created" $LINENO

echo "CODEVALID_TEST_ASSERTION_OK:api_22670402_5"
