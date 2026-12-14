#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

CASE_ID="api_37441830_6"
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="AmountValidationRider${SUFFIX}"
RIDER_PIN="7142"
EXPENSE_DATE="2026-11-16"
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
cv_step When "rider submits an expense with amount 0, then with amount -10, and then with amount 0.01" $LINENO

cv_http POST /api/expenses "${AUTH[@]}" \
  -F "expenseDate=${EXPENSE_DATE}" \
  -F "amount=0"
STATUS_ZERO="$CV_HTTP_STATUS"
BODY_ZERO="$CV_HTTP_BODY"

cv_http POST /api/expenses "${AUTH[@]}" \
  -F "expenseDate=${EXPENSE_DATE}" \
  -F "amount=-10"
STATUS_NEG="$CV_HTTP_STATUS"
BODY_NEG="$CV_HTTP_BODY"

cv_http POST /api/expenses "${AUTH[@]}" \
  -F "expenseDate=${EXPENSE_DATE}" \
  -F "amount=0.01"
STATUS_VALID="$CV_HTTP_STATUS"
BODY_VALID="$CV_HTTP_BODY"
EXPENSE_ID="$(printf '%s' "$BODY_VALID" | jq -r '.expenseId // empty')"

# Then
cv_step Then "amounts 0 and -10 are rejected with amount messages and nothing saved; 0.01 is accepted" $LINENO

# Assert amount=0 is rejected
[ "$STATUS_ZERO" = "400" ] || cv_fail "expected 400 for amount=0 got $STATUS_ZERO: $BODY_ZERO" $LINENO
ERR_CODE_ZERO="$(printf '%s' "$BODY_ZERO" | jq -r '.code // empty')"
[ "$ERR_CODE_ZERO" = "VALIDATION_FAILED" ] || cv_fail "expected VALIDATION_FAILED for amount=0 got $ERR_CODE_ZERO" $LINENO
ERR_MSG_ZERO="$(printf '%s' "$BODY_ZERO" | jq -r '.message // empty')"
echo "$ERR_MSG_ZERO" | grep -qi "amount" || cv_fail "expected error message to mention amount for amount=0, got: $ERR_MSG_ZERO" $LINENO

# Assert amount=-10 is rejected
[ "$STATUS_NEG" = "400" ] || cv_fail "expected 400 for amount=-10 got $STATUS_NEG: $BODY_NEG" $LINENO
ERR_CODE_NEG="$(printf '%s' "$BODY_NEG" | jq -r '.code // empty')"
[ "$ERR_CODE_NEG" = "VALIDATION_FAILED" ] || cv_fail "expected VALIDATION_FAILED for amount=-10 got $ERR_CODE_NEG" $LINENO
ERR_MSG_NEG="$(printf '%s' "$BODY_NEG" | jq -r '.message // empty')"
echo "$ERR_MSG_NEG" | grep -qi "amount" || cv_fail "expected error message to mention amount for amount=-10, got: $ERR_MSG_NEG" $LINENO

# Assert amount=0.01 is accepted
[ "$STATUS_VALID" = "201" ] || cv_fail "expected 201 for amount=0.01 got $STATUS_VALID: $BODY_VALID" $LINENO
[ -n "$EXPENSE_ID" ] || cv_fail "expected expenseId in confirmation got: $BODY_VALID" $LINENO

# Verify expenses list: only 1 expense exists and it has amount 0.01
cv_http GET /api/expenses "${AUTH[@]}"
[ "$CV_HTTP_STATUS" = "200" ] || cv_fail "expected 200 from GET /api/expenses got $CV_HTTP_STATUS" $LINENO
COUNT="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenseCount')"
[ "$COUNT" = "1" ] || cv_fail "expected expenseCount 1 got $COUNT" $LINENO
EXPENSES_LEN="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenses | length')"
[ "$EXPENSES_LEN" = "1" ] || cv_fail "expected 1 expense in history got $EXPENSES_LEN" $LINENO
SAVED_AMOUNT="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenses[0].amount')"
[ "$SAVED_AMOUNT" = "0.01" ] || cv_fail "expected saved expense amount 0.01 got $SAVED_AMOUNT" $LINENO
SAVED_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenses[0].expenseId')"
[ "$SAVED_ID" = "$EXPENSE_ID" ] || cv_fail "expected saved expenseId $EXPENSE_ID got $SAVED_ID" $LINENO

# Cleanup
cv_step Cleanup "delete the created 0.01 expense" $LINENO
if [ -n "$EXPENSE_ID" ]; then
  cv_http DELETE "/api/expenses/${EXPENSE_ID}" "${AUTH[@]}"
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_37441830_6"
