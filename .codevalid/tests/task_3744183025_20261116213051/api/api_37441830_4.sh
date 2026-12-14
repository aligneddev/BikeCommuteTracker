#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

CASE_ID="api_37441830_4"
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="MissingDateRider${SUFFIX}"
RIDER_PIN="5928"
EXPENSE_AMOUNT="35.00"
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
cv_step When "rider submits an expense with an amount but no date" $LINENO
cv_http POST /api/expenses "${AUTH[@]}" \
  -F "amount=${EXPENSE_AMOUNT}"

# Then
cv_step Then "saving is blocked with a field-level message on Date and nothing is saved" $LINENO
[ "$CV_HTTP_STATUS" = "400" ] || cv_fail "expected 400 from POST /api/expenses without date got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO
ERR_CODE="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.code // empty')"
[ "$ERR_CODE" = "VALIDATION_FAILED" ] || cv_fail "expected code VALIDATION_FAILED got ${ERR_CODE}" $LINENO
ERR_MSG="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.message // empty')"
echo "$ERR_MSG" | grep -qi "date" || cv_fail "expected error message to mention date, got: ${ERR_MSG}" $LINENO

cv_http GET /api/expenses "${AUTH[@]}"
[ "$CV_HTTP_STATUS" = "200" ] || cv_fail "expected 200 from GET /api/expenses got $CV_HTTP_STATUS" $LINENO
COUNT="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenseCount')"
[ "$COUNT" = "0" ] || cv_fail "expected expenseCount 0 got ${COUNT}" $LINENO
EXPENSES_LEN="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenses | length')"
[ "$EXPENSES_LEN" = "0" ] || cv_fail "expected 0 expenses in history got ${EXPENSES_LEN}" $LINENO

# Cleanup
cv_step Cleanup "verify no expense was created to clean up" $LINENO
# No expense was created; nothing to delete

echo "CODEVALID_TEST_ASSERTION_OK:api_37441830_4"
