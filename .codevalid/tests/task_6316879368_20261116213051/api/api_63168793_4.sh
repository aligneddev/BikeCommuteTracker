#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case: api_63168793_4 — CSV file size limit of 5 MB is enforced
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="FileSizeRider${SUFFIX}"
RIDER_PIN="4821"
WORK_DIR="$(mktemp -d)"
CSV_EXACT_5MB="${WORK_DIR}/exact_5mb_${SUFFIX}.csv"
CSV_OVER_5MB="${WORK_DIR}/over_5mb_${SUFFIX}.csv"

RIDER_ID=""
JOB_ID=""
EXACT_STATUS=""
EXACT_BODY=""
OVER_STATUS=""
OVER_BODY=""

# Given
cv_step Given "Sign up a rider, verify initial zero expenses, and generate CSV files of exactly 5 MB and just over 5 MB" $LINENO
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

cv_prereq "Generate CSV of exactly 5 MB (5,242,880 bytes) and CSV just over 5 MB (5,242,881 bytes)" $LINENO
# Header: Date,Amount,Note,Extra\n (23 bytes)
# Row: 2026-03-01,10.00,Valid," (24 bytes)
# Suffix: "\n (2 bytes)
# Total fixed = 49 bytes.
pad_len_exact=$(( 5242880 - 49 ))
{
  printf 'Date,Amount,Note,Extra\n'
  printf '2026-03-01,10.00,Valid,"'
  head -c "$pad_len_exact" /dev/zero | tr '\0' 'a'
  printf '"\n'
} > "$CSV_EXACT_5MB"

pad_len_over=$(( 5242880 + 1 - 49 ))
{
  printf 'Date,Amount,Note,Extra\n'
  printf '2026-03-01,10.00,Valid,"'
  head -c "$pad_len_over" /dev/zero | tr '\0' 'a'
  printf '"\n'
} > "$CSV_OVER_5MB"

# When
cv_step When "Upload the 5 MB CSV and the over 5 MB CSV for expense import preview" $LINENO
cv_http POST /api/expense-imports/preview \
  -H "X-User-Id: ${RIDER_ID}" \
  -F "file=@${CSV_EXACT_5MB};type=text/csv;filename=exact_5mb_${SUFFIX}.csv"
EXACT_STATUS="$CV_HTTP_STATUS"
EXACT_BODY="$CV_HTTP_BODY"
JOB_ID="$(printf '%s' "$EXACT_BODY" | jq -r '.jobId // empty' 2>/dev/null || true)"

cv_http POST /api/expense-imports/preview \
  -H "X-User-Id: ${RIDER_ID}" \
  -F "file=@${CSV_OVER_5MB};type=text/csv;filename=over_5mb_${SUFFIX}.csv"
OVER_STATUS="$CV_HTTP_STATUS"
OVER_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "5 MB file is accepted with preview, over 5 MB file is rejected with 400 and 'Please upload a .csv file.', producing no preview and no expenses" $LINENO
FAILURES=()

# Exact 5 MB assertions
if [ "$EXACT_STATUS" != "200" ]; then
  FAILURES+=("exact 5 MB upload expected status 200 got ${EXACT_STATUS}: ${EXACT_BODY}")
fi
if [ -z "$JOB_ID" ]; then
  FAILURES+=("exact 5 MB upload expected valid jobId in preview response got '${EXACT_BODY}'")
fi
TOTAL_ROWS="$(printf '%s' "$EXACT_BODY" | jq -r '.totalRows // empty' 2>/dev/null || true)"
if [ "$TOTAL_ROWS" != "1" ]; then
  FAILURES+=("exact 5 MB preview expected totalRows 1 got '${TOTAL_ROWS}'")
fi
VALID_ROWS="$(printf '%s' "$EXACT_BODY" | jq -r '.validRows // empty' 2>/dev/null || true)"
if [ "$VALID_ROWS" != "1" ]; then
  FAILURES+=("exact 5 MB preview expected validRows 1 got '${VALID_ROWS}'")
fi

# Over 5 MB assertions
if [ "$OVER_STATUS" != "400" ]; then
  FAILURES+=("over 5 MB upload expected status 400 got ${OVER_STATUS}: ${OVER_BODY}")
fi
OVER_MSG="$(printf '%s' "$OVER_BODY" | jq -r '.message // empty')"
if [ "$OVER_MSG" != "Please upload a .csv file." ]; then
  FAILURES+=("over 5 MB upload expected message 'Please upload a .csv file.' got '${OVER_MSG}'")
fi
OVER_JOB_ID="$(printf '%s' "$OVER_BODY" | jq -r '.jobId // empty')"
if [ -n "$OVER_JOB_ID" ]; then
  FAILURES+=("over 5 MB upload expected no jobId produced got '${OVER_JOB_ID}'")
fi

# Expense history assertions: no expenses created
cv_http GET /api/expenses 200 -H "X-User-Id: ${RIDER_ID}"
HIST_COUNT="$(printf '%s' "$CV_HTTP_BODY" | jq '.expenses | length')"
if [ "$HIST_COUNT" != "0" ]; then
  FAILURES+=("expected 0 expenses in history got ${HIST_COUNT}")
fi

if [ "${#FAILURES[@]}" -gt 0 ]; then
  MSG="$(printf '%s; ' "${FAILURES[@]}")"
  if [ -n "$JOB_ID" ]; then
    command curl -s -o /dev/null -X DELETE -H "X-User-Id: ${RIDER_ID}" "${BASE_URL}/api/expense-imports/${JOB_ID}" || true
  fi
  if [ -n "$RIDER_ID" ]; then
    for id in $(curl -sS -H "X-User-Id: ${RIDER_ID}" "${BASE_URL}/api/expenses" | jq -r '.expenses[]?.expenseId // empty' 2>/dev/null || true); do
      command curl -s -o /dev/null -X DELETE -H "X-User-Id: ${RIDER_ID}" "${BASE_URL}/api/expenses/${id}" || true
    done
  fi
  rm -rf "$WORK_DIR"
  cv_fail "${MSG}" $LINENO
fi

# Cleanup
cv_step Cleanup "Remove temporary directory and clean up rider expenses and import job" $LINENO
if [ -n "$JOB_ID" ]; then
  cv_http DELETE "/api/expense-imports/${JOB_ID}" -H "X-User-Id: ${RIDER_ID}" || true
fi
if [ -n "$RIDER_ID" ]; then
  for id in $(curl -sS -H "X-User-Id: ${RIDER_ID}" "${BASE_URL}/api/expenses" | jq -r '.expenses[]?.expenseId // empty' 2>/dev/null || true); do
    cv_http DELETE "/api/expenses/${id}" -H "X-User-Id: ${RIDER_ID}" || true
  done
fi
rm -rf "$WORK_DIR"

echo "CODEVALID_TEST_ASSERTION_OK:api_63168793_4"
