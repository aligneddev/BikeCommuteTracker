#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

CASE_ID="api_37441830_3"
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="NoNoteNoReceiptRider${SUFFIX}"
RIDER_PIN="3914"
EXPENSE_DATE="2026-11-16"
EXPENSE_AMOUNT="45.50"
EXPENSE_ID=""
RIDER_ID=""

# Given
cv_step Given "a signed-up, identified rider with no existing expenses" $LINENO
cv_prereq "sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "$(jq -cn --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')"
[ "$CV_HTTP_STATUS" = "201" ] || cv_fail "expected 201 from signup got $CV_HTTP_STATUS" $LINENO

cv_prereq "identify rider (sign in)" $LINENO
cv_http POST /api/users/identify "$(jq -cn --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')"
[ "$CV_HTTP_STATUS" = "200" ] || cv_fail "expected 200 from identify got $CV_HTTP_STATUS" $LINENO
RIDER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')"
[ -n "$RIDER_ID" ] || cv_fail "expected userId in identify response got: $CV_HTTP_BODY" $LINENO
AUTH=(-H "X-User-Id: ${RIDER_ID}")

# When
cv_step When "rider submits an expense with only date and positive amount" $LINENO
cv_http POST /api/expenses "${AUTH[@]}" \
  -F "expenseDate=${EXPENSE_DATE}" \
  -F "amount=${EXPENSE_AMOUNT}"
[ "$CV_HTTP_STATUS" = "201" ] || cv_fail "expected 201 confirmation from POST /api/expenses got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO
EXPENSE_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenseId // empty')"

# Then
cv_step Then "expense is saved with no note and no receipt, confirmation returned, and appears in list" $LINENO
[ -n "$EXPENSE_ID" ] || cv_fail "expected expenseId in confirmation got: $CV_HTTP_BODY" $LINENO
ATTACHED="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.receiptAttached')"
[ "$ATTACHED" = "false" ] || cv_fail "expected receiptAttached=false got ${ATTACHED}" $LINENO
RECEIPT_ERR="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.receiptError // empty')"
[ -z "$RECEIPT_ERR" ] || cv_fail "expected no receiptError got: ${RECEIPT_ERR}" $LINENO
CONF_RIDER="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.riderId')"
[ "$CONF_RIDER" = "$RIDER_ID" ] || cv_fail "expected confirmation riderId ${RIDER_ID} got ${CONF_RIDER}" $LINENO

cv_http GET /api/expenses "${AUTH[@]}"
[ "$CV_HTTP_STATUS" = "200" ] || cv_fail "expected 200 from GET /api/expenses got $CV_HTTP_STATUS" $LINENO
ROW="$(printf '%s' "$CV_HTTP_BODY" | jq -c --argjson id "$EXPENSE_ID" '[.expenses[] | select(.expenseId == $id)] | first // empty')"
[ -n "$ROW" ] || cv_fail "expected expense ${EXPENSE_ID} in expense list got: $CV_HTTP_BODY" $LINENO
ROW_DATE="$(printf '%s' "$ROW" | jq -r '.expenseDate')"
case "$ROW_DATE" in "${EXPENSE_DATE}"*) ;; *) cv_fail "expected expenseDate ${EXPENSE_DATE} got ${ROW_DATE}" $LINENO ;; esac
AMOUNT_OK="$(printf '%s' "$ROW" | jq --argjson a "$EXPENSE_AMOUNT" '.amount == $a')"
[ "$AMOUNT_OK" = "true" ] || cv_fail "expected amount ${EXPENSE_AMOUNT} got $(printf '%s' "$ROW" | jq -r '.amount')" $LINENO
ROW_NOTE="$(printf '%s' "$ROW" | jq -r '.notes // empty')"
[ -z "$ROW_NOTE" ] || cv_fail "expected notes to be null or empty got '${ROW_NOTE}'" $LINENO
ROW_RECEIPT="$(printf '%s' "$ROW" | jq -r '.hasReceipt')"
[ "$ROW_RECEIPT" = "false" ] || cv_fail "expected hasReceipt=false in list got ${ROW_RECEIPT}" $LINENO
ROW_VERSION="$(printf '%s' "$ROW" | jq -r '.version')"
[ "$ROW_VERSION" = "1" ] || cv_fail "expected version 1 for new expense got ${ROW_VERSION}" $LINENO
COUNT="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenseCount')"
[ "$COUNT" = "1" ] || cv_fail "expected expenseCount 1 got ${COUNT}" $LINENO
TOTAL_OK="$(printf '%s' "$CV_HTTP_BODY" | jq --argjson a "$EXPENSE_AMOUNT" '.totalAmount == $a')"
[ "$TOTAL_OK" = "true" ] || cv_fail "expected totalAmount ${EXPENSE_AMOUNT} got $(printf '%s' "$CV_HTTP_BODY" | jq -r '.totalAmount')" $LINENO

# Cleanup
cv_step Cleanup "delete the created expense" $LINENO
if [ -n "$EXPENSE_ID" ]; then
  cv_http DELETE "/api/expenses/${EXPENSE_ID}" "${AUTH[@]}"
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_37441830_3"
