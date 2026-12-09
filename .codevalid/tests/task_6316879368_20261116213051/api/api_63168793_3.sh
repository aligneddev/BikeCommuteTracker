#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case: api_63168793_3 — Non-CSV file is rejected
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="RejectNonCsvRider${SUFFIX}"
RIDER_PIN="4821"
WORK_DIR="$(mktemp -d)"
XLSX_FILE="${WORK_DIR}/expenses-${SUFFIX}.xlsx"
TXT_FILE="${WORK_DIR}/expenses-${SUFFIX}.txt"

RIDER_ID=""
XLSX_STATUS=""
XLSX_BODY=""
TXT_STATUS=""
TXT_BODY=""

# Given
cv_step Given "Sign up a rider and prepare non-CSV files (.xlsx and .txt)" $LINENO
cv_prereq "Sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 201
RIDER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')"
if [ -z "$RIDER_ID" ]; then
  cv_fail "expected userId in signup response got '${CV_HTTP_BODY}'" $LINENO
fi

cv_prereq "Confirm rider initially has 0 saved expenses" $LINENO
cv_http GET /api/expenses 200 -H "X-User-Id: ${RIDER_ID}"
PRE_COUNT="$(printf '%s' "$CV_HTTP_BODY" | jq '.expenses | length')"
if [ "$PRE_COUNT" != "0" ]; then
  cv_fail "expected 0 saved expenses before test got ${PRE_COUNT}" $LINENO
fi

cv_prereq "Create non-CSV test files (.xlsx and .txt)" $LINENO
echo "Fake XLSX binary data" > "$XLSX_FILE"
cat >"$TXT_FILE" <<TXT
Date,Amount,Note
2026-03-01,12.50,Chain lube
TXT

# When
cv_step When "Upload non-CSV files (.xlsx and .txt) for expense import preview" $LINENO
cv_http POST /api/expense-imports/preview \
  -H "X-User-Id: ${RIDER_ID}" \
  -F "file=@${XLSX_FILE};filename=expenses-${SUFFIX}.xlsx"
XLSX_STATUS="$CV_HTTP_STATUS"
XLSX_BODY="$CV_HTTP_BODY"

cv_http POST /api/expense-imports/preview \
  -H "X-User-Id: ${RIDER_ID}" \
  -F "file=@${TXT_FILE};filename=expenses-${SUFFIX}.txt"
TXT_STATUS="$CV_HTTP_STATUS"
TXT_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "Uploads are rejected with 400 and 'Please upload a .csv file.', no preview is produced, and no expenses are created" $LINENO
FAILURES=()

# XLSX assertions
if [ "$XLSX_STATUS" != "400" ]; then
  FAILURES+=("XLSX upload expected status 400 got ${XLSX_STATUS}: ${XLSX_BODY}")
fi
XLSX_MSG="$(printf '%s' "$XLSX_BODY" | jq -r '.message // empty')"
if [ "$XLSX_MSG" != "Please upload a .csv file." ]; then
  FAILURES+=("XLSX upload expected message 'Please upload a .csv file.' got '${XLSX_MSG}'")
fi
XLSX_CODE="$(printf '%s' "$XLSX_BODY" | jq -r '.code // empty')"
if [ "$XLSX_CODE" != "VALIDATION_FAILED" ]; then
  FAILURES+=("XLSX upload expected code 'VALIDATION_FAILED' got '${XLSX_CODE}'")
fi
XLSX_JOB_ID="$(printf '%s' "$XLSX_BODY" | jq -r '.jobId // empty')"
if [ -n "$XLSX_JOB_ID" ]; then
  FAILURES+=("XLSX upload expected no jobId produced got '${XLSX_JOB_ID}'")
fi

# TXT assertions
if [ "$TXT_STATUS" != "400" ]; then
  FAILURES+=("TXT upload expected status 400 got ${TXT_STATUS}: ${TXT_BODY}")
fi
TXT_MSG="$(printf '%s' "$TXT_BODY" | jq -r '.message // empty')"
if [ "$TXT_MSG" != "Please upload a .csv file." ]; then
  FAILURES+=("TXT upload expected message 'Please upload a .csv file.' got '${TXT_MSG}'")
fi
TXT_CODE="$(printf '%s' "$TXT_BODY" | jq -r '.code // empty')"
if [ "$TXT_CODE" != "VALIDATION_FAILED" ]; then
  FAILURES+=("TXT upload expected code 'VALIDATION_FAILED' got '${TXT_CODE}'")
fi
TXT_JOB_ID="$(printf '%s' "$TXT_BODY" | jq -r '.jobId // empty')"
if [ -n "$TXT_JOB_ID" ]; then
  FAILURES+=("TXT upload expected no jobId produced got '${TXT_JOB_ID}'")
fi

# Expense history assertions: no expenses created
cv_http GET /api/expenses 200 -H "X-User-Id: ${RIDER_ID}"
HIST_COUNT="$(printf '%s' "$CV_HTTP_BODY" | jq '.expenses | length')"
if [ "$HIST_COUNT" != "0" ]; then
  FAILURES+=("expected 0 expenses in history got ${HIST_COUNT}")
fi

if [ "${#FAILURES[@]}" -gt 0 ]; then
  MSG="$(printf '%s; ' "${FAILURES[@]}")"
  if [ -n "$RIDER_ID" ]; then
    for id in $(curl -sS -H "X-User-Id: ${RIDER_ID}" "${BASE_URL}/api/expenses" | jq -r '.expenses[]?.expenseId // empty' 2>/dev/null || true); do
      curl -sS -X DELETE -H "X-User-Id: ${RIDER_ID}" "${BASE_URL}/api/expenses/${id}" || true
    done
  fi
  rm -rf "$WORK_DIR"
  cv_fail "${MSG}" $LINENO
fi

# Cleanup
cv_step Cleanup "Remove temporary directory and clean up any rider expenses" $LINENO
if [ -n "$RIDER_ID" ]; then
  for id in $(curl -sS -H "X-User-Id: ${RIDER_ID}" "${BASE_URL}/api/expenses" | jq -r '.expenses[]?.expenseId // empty' 2>/dev/null || true); do
    cv_http DELETE "/api/expenses/${id}" -H "X-User-Id: ${RIDER_ID}" || true
  done
fi
rm -rf "$WORK_DIR"

echo "CODEVALID_TEST_ASSERTION_OK:api_63168793_3"
