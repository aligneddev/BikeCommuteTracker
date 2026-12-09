#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_31932189_3"
SUFFIX="$(date +%s%N)"
PIN="4826"
WORK_DIR="$(mktemp -d)"
RECEIPT_FILE="${WORK_DIR}/receipt.png"

# Given
cv_step Given "a rider with one expense with a receipt attached and one without" $LINENO
cv_prereq "create receipt file" $LINENO
printf '\x89PNG\r\n\x1a\n' > "$RECEIPT_FILE"

cv_prereq "sign up rider" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "Exp Entry $SUFFIX" --arg p "$PIN" '{name:$n,pin:$p}')"
if [ "$CV_HTTP_STATUS" != "201" ]; then
  cv_fail "expected 201 from signup got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO
fi
RIDER_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')

cv_prereq "record expense with receipt attached" $LINENO
cv_http POST /api/expenses \
  -H "X-User-Id: $RIDER_ID" \
  -F "expenseDate=2026-05-10" \
  -F "amount=45.50" \
  -F "notes=Receipt expense note $SUFFIX" \
  -F "receipt=@${RECEIPT_FILE};type=image/png;filename=receipt.png"
if [ "$CV_HTTP_STATUS" != "201" ]; then
  cv_fail "expected 201 recording expense with receipt got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO
fi
EXP_WITH_RECEIPT_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenseId')

cv_prereq "record expense without receipt attached" $LINENO
cv_http POST /api/expenses \
  -H "X-User-Id: $RIDER_ID" \
  -F "expenseDate=2026-05-08" \
  -F "amount=12.25" \
  -F "notes=No receipt expense note $SUFFIX"
if [ "$CV_HTTP_STATUS" != "201" ]; then
  cv_fail "expected 201 recording expense without receipt got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO
fi
EXP_WITHOUT_RECEIPT_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenseId')

# When
cv_step When "the rider requests the expense history list" $LINENO
cv_http GET /api/expenses 200 -H "X-User-Id: $RIDER_ID"
HISTORY="$CV_HTTP_BODY"

# Then
cv_step Then "each expense entry shows its date, its amount, a note preview and receipt indicator" $LINENO
COUNT=$(printf '%s' "$HISTORY" | jq -r '.expenseCount')
if [ "$COUNT" != "2" ]; then
  cv_fail "expected expenseCount 2 got $COUNT" $LINENO
fi

ROW_WITH=$(printf '%s' "$HISTORY" | jq -c --argjson id "$EXP_WITH_RECEIPT_ID" '.expenses[] | select(.expenseId == $id)')
if [ -z "$ROW_WITH" ]; then
  cv_fail "expected expense with receipt $EXP_WITH_RECEIPT_ID in list got $HISTORY" $LINENO
fi

DATE_WITH=$(printf '%s' "$ROW_WITH" | jq -r '.expenseDate[0:10]')
if [ "$DATE_WITH" != "2026-05-10" ]; then
  cv_fail "expected expenseDate 2026-05-10 got $DATE_WITH" $LINENO
fi

if ! printf '%s' "$ROW_WITH" | jq -e '(.amount * 100 | round) == 4550' >/dev/null; then
  cv_fail "expected amount 45.50 got $(printf '%s' "$ROW_WITH" | jq -r '.amount')" $LINENO
fi

NOTE_WITH=$(printf '%s' "$ROW_WITH" | jq -r '.notes')
if [ "$NOTE_WITH" != "Receipt expense note $SUFFIX" ]; then
  cv_fail "expected note 'Receipt expense note $SUFFIX' got '$NOTE_WITH'" $LINENO
fi

HAS_RECEIPT_WITH=$(printf '%s' "$ROW_WITH" | jq -r '.hasReceipt')
if [ "$HAS_RECEIPT_WITH" != "true" ]; then
  cv_fail "expected hasReceipt=true for expense with receipt got $HAS_RECEIPT_WITH" $LINENO
fi

ROW_WITHOUT=$(printf '%s' "$HISTORY" | jq -c --argjson id "$EXP_WITHOUT_RECEIPT_ID" '.expenses[] | select(.expenseId == $id)')
if [ -z "$ROW_WITHOUT" ]; then
  cv_fail "expected expense without receipt $EXP_WITHOUT_RECEIPT_ID in list got $HISTORY" $LINENO
fi

DATE_WITHOUT=$(printf '%s' "$ROW_WITHOUT" | jq -r '.expenseDate[0:10]')
if [ "$DATE_WITHOUT" != "2026-05-08" ]; then
  cv_fail "expected expenseDate 2026-05-08 got $DATE_WITHOUT" $LINENO
fi

if ! printf '%s' "$ROW_WITHOUT" | jq -e '(.amount * 100 | round) == 1225' >/dev/null; then
  cv_fail "expected amount 12.25 got $(printf '%s' "$ROW_WITHOUT" | jq -r '.amount')" $LINENO
fi

NOTE_WITHOUT=$(printf '%s' "$ROW_WITHOUT" | jq -r '.notes')
if [ "$NOTE_WITHOUT" != "No receipt expense note $SUFFIX" ]; then
  cv_fail "expected note 'No receipt expense note $SUFFIX' got '$NOTE_WITHOUT'" $LINENO
fi

HAS_RECEIPT_WITHOUT=$(printf '%s' "$ROW_WITHOUT" | jq -r '.hasReceipt')
if [ "$HAS_RECEIPT_WITHOUT" != "false" ]; then
  cv_fail "expected hasReceipt=false for expense without receipt got $HAS_RECEIPT_WITHOUT" $LINENO
fi

# Cleanup
cv_step Cleanup "delete the created expenses and temporary files" $LINENO
cv_http DELETE "/api/expenses/$EXP_WITH_RECEIPT_ID" -H "X-User-Id: $RIDER_ID"
cv_http DELETE "/api/expenses/$EXP_WITHOUT_RECEIPT_ID" -H "X-User-Id: $RIDER_ID"
rm -rf "$WORK_DIR"

echo "CODEVALID_TEST_ASSERTION_OK:api_31932189_3"
