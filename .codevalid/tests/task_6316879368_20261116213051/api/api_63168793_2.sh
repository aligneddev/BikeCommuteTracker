#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case: api_63168793_2 — Uploading a preview creates no expenses before confirmation
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="PreviewOnlyRider${SUFFIX}"
RIDER_PIN="4821"
WORK_DIR="$(mktemp -d)"
CSV_FILE="${WORK_DIR}/expenses-${SUFFIX}.csv"

EXISTING_NOTE="Pre-existing service ${SUFFIX}"
NOTE1="Chain lube ${SUFFIX}"
NOTE2="Brake pads ${SUFFIX}"
NOTE3="Tube ${SUFFIX}"

JOB_ID=""
EXISTING_EXPENSE_ID=""

# Helper to find an expense row by date (YYYY-MM-DD), amount, and note in history.
find_expense() {
  local body="$1" date="$2" amount="$3" note="$4"
  printf '%s' "$body" | jq -c --arg d "$date" --argjson a "$amount" --arg n "$note" \
    '[.expenses[] | select((.expenseDate | tostring | startswith($d)) and (.amount == $a) and (.notes == $n))]'
}

# Given
cv_step Given "Sign up a rider, record an existing expense, and prepare a valid CSV file" $LINENO
cv_prereq "Sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 201
RIDER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')"
if [ -z "$RIDER_ID" ]; then
  cv_fail "expected userId in signup response got '${CV_HTTP_BODY}'" $LINENO
fi

cv_prereq "Record a pre-existing expense for rider" $LINENO
cv_http POST /api/expenses 201 -H "X-User-Id: ${RIDER_ID}" \
  -F "expenseDate=2026-01-15" -F "amount=35.50" -F "notes=${EXISTING_NOTE}"
EXISTING_EXPENSE_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenseId // empty')"
if [ -z "$EXISTING_EXPENSE_ID" ]; then
  cv_fail "expected expenseId from POST /api/expenses got '${CV_HTTP_BODY}'" $LINENO
fi

cv_prereq "Verify rider initially has exactly 1 expense in history" $LINENO
cv_http GET /api/expenses 200 -H "X-User-Id: ${RIDER_ID}"
INITIAL_COUNT="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenseCount')"
if [ "$INITIAL_COUNT" != "1" ]; then
  cv_fail "expected 1 initial saved expense got ${INITIAL_COUNT}" $LINENO
fi

cv_prereq "Write a 3-row valid CSV with distinct dates and notes" $LINENO
cat >"$CSV_FILE" <<CSV
Date,Amount,Note
2026-03-01,12.50,${NOTE1}
2026-03-05,45.00,${NOTE2}
2026-03-09,8.75,${NOTE3}
CSV

# When
cv_step When "Upload the CSV for preview without confirming the import" $LINENO
cv_http POST /api/expense-imports/preview \
  -H "X-User-Id: ${RIDER_ID}" \
  -F "file=@${CSV_FILE};type=text/csv;filename=expenses-${SUFFIX}.csv"
PREVIEW_STATUS="$CV_HTTP_STATUS"
PREVIEW_BODY="$CV_HTTP_BODY"
JOB_ID="$(printf '%s' "$PREVIEW_BODY" | jq -r '.jobId // empty' 2>/dev/null || true)"

# Then
cv_step Then "Preview succeeds and rider's expense history is unchanged with no expenses from the CSV file" $LINENO
if [ "$PREVIEW_STATUS" != "200" ]; then
  cv_fail "expected 200 from preview got ${PREVIEW_STATUS}: ${PREVIEW_BODY}" $LINENO
fi

if [ -z "$JOB_ID" ]; then
  cv_fail "expected non-empty jobId in preview response got '${PREVIEW_BODY}'" $LINENO
fi

FAILURES=()

# Preview structure assertions
TOTAL="$(printf '%s' "$PREVIEW_BODY" | jq -r '.totalRows')"
VALID="$(printf '%s' "$PREVIEW_BODY" | jq -r '.validRows')"
INVALID="$(printf '%s' "$PREVIEW_BODY" | jq -r '.invalidRows')"
DUP_COUNT="$(printf '%s' "$PREVIEW_BODY" | jq -r '.duplicateCount')"
ERR_COUNT="$(printf '%s' "$PREVIEW_BODY" | jq -r '(.errors // []) | length')"
DUP_LIST="$(printf '%s' "$PREVIEW_BODY" | jq -r '(.duplicates // []) | length')"
CAN_CONFIRM="$(printf '%s' "$PREVIEW_BODY" | jq -r '.canConfirmImport')"

[ "$TOTAL" = "3" ] || FAILURES+=("preview totalRows expected 3 got ${TOTAL}")
[ "$VALID" = "3" ] || FAILURES+=("preview validRows expected 3 got ${VALID}")
[ "$INVALID" = "0" ] || FAILURES+=("preview invalidRows expected 0 got ${INVALID}")
[ "$DUP_COUNT" = "0" ] || FAILURES+=("preview duplicateCount expected 0 got ${DUP_COUNT}")
[ "$ERR_COUNT" = "0" ] || FAILURES+=("preview errors expected empty got ${ERR_COUNT}")
[ "$DUP_LIST" = "0" ] || FAILURES+=("preview duplicates expected empty got ${DUP_LIST}")
[ "$CAN_CONFIRM" = "true" ] || FAILURES+=("preview canConfirmImport expected true got ${CAN_CONFIRM}")

# Expense history assertions — verify unconfirmed preview created zero expenses
cv_http GET /api/expenses 200 -H "X-User-Id: ${RIDER_ID}"
HIST_BODY="$CV_HTTP_BODY"
HIST_COUNT="$(printf '%s' "$HIST_BODY" | jq -r '.expenseCount')"
HIST_LEN="$(printf '%s' "$HIST_BODY" | jq '.expenses | length')"

[ "$HIST_COUNT" = "1" ] || FAILURES+=("expense history expected count 1 got ${HIST_COUNT}")
[ "$HIST_LEN" = "1" ] || FAILURES+=("expense history expected 1 expense in list got ${HIST_LEN}")

SAVED_ID="$(printf '%s' "$HIST_BODY" | jq -r '.expenses[0].expenseId // empty')"
if [ "$SAVED_ID" != "$EXISTING_EXPENSE_ID" ]; then
  FAILURES+=("expected pre-existing expenseId ${EXISTING_EXPENSE_ID} got ${SAVED_ID}")
fi

# Ensure none of the CSV rows exist in the expense history
for spec in "2026-03-01|12.50|${NOTE1}" "2026-03-05|45.00|${NOTE2}" "2026-03-09|8.75|${NOTE3}"; do
  IFS='|' read -r d a n <<<"$spec"
  MATCH="$(find_expense "$HIST_BODY" "$d" "$a" "$n")"
  M_LEN="$(printf '%s' "$MATCH" | jq 'length')"
  if [ "$M_LEN" != "0" ]; then
    FAILURES+=("expected 0 expenses matching CSV row ${d} ${a} '${n}' but found ${M_LEN}")
  fi
done

if [ "${#FAILURES[@]}" -gt 0 ]; then
  MSG="$(printf '%s; ' "${FAILURES[@]}")"
  if [ -n "$EXISTING_EXPENSE_ID" ]; then
    command curl -s -o /dev/null -X DELETE -H "X-User-Id: ${RIDER_ID}" "${BASE_URL}/api/expenses/${EXISTING_EXPENSE_ID}" || true
  fi
  if [ -n "$JOB_ID" ]; then
    command curl -s -o /dev/null -X DELETE -H "X-User-Id: ${RIDER_ID}" "${BASE_URL}/api/expense-imports/${JOB_ID}" || true
  fi
  rm -rf "$WORK_DIR"
  cv_fail "${MSG}" $LINENO
fi

# Cleanup
cv_step Cleanup "Delete existing expense and preview import job" $LINENO
if [ -n "$EXISTING_EXPENSE_ID" ]; then
  cv_http DELETE "/api/expenses/${EXISTING_EXPENSE_ID}" -H "X-User-Id: ${RIDER_ID}"
fi
if [ -n "$JOB_ID" ]; then
  cv_http DELETE "/api/expense-imports/${JOB_ID}" -H "X-User-Id: ${RIDER_ID}"
fi
rm -rf "$WORK_DIR"

echo "CODEVALID_TEST_ASSERTION_OK:api_63168793_2"
