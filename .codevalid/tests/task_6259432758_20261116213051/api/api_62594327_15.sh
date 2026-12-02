#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case api_62594327_15: Net expense equals total saved, non-deleted manual expenses
# minus oil-change savings, and it may be negative.
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)-$$"
TODAY="$(date -u +%Y-%m-%d)"
RIDER_NAME="net-exp-${SUFFIX}"
RIDER_PIN="4821"
USER_ID=""
RIDE_IDS=()
EXPENSE_IDS=()

num_close() {
  local val="$1" exp="$2" tol="${3:-0.01}"
  awk -v v="$val" -v e="$exp" -v t="$tol" 'BEGIN{d=v-e; if(d<0)d=-d; exit !(d<=t)}'
}

# Given
cv_step Given "Rider with saved manual expenses (one deleted), oil price, and miles for oil savings" $LINENO

cv_prereq "Sign up and sign in rider" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 201
USER_ID="$(jq -r '.userId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$USER_ID" ] || cv_fail "expected userId from signup" $LINENO
cv_http POST /api/users/identify "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 200

cv_prereq "Configure oil change price=75.00" $LINENO
cv_http PUT /api/users/me/settings '{"oilChangePrice":75.00}' 200 -H "X-User-Id: ${USER_ID}"

cv_prereq "Record 15 rides of 200 miles (3,000 miles total -> 1 oil change interval)" $LINENO
for i in $(seq 1 15); do
  cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${TODAY}T08:00:00\",\"miles\":200,\"weatherUserOverridden\":false}" 201 -H "X-User-Id: ${USER_ID}"
  rid="$(jq -r '.rideId // empty' <<<"$CV_HTTP_BODY")"
  [ -n "$rid" ] || cv_fail "failed recording ride ${i}" $LINENO
  RIDE_IDS+=("$rid")
done

cv_prereq "Record manual expenses: 30.00, 20.00, and 200.00" $LINENO
cv_http POST /api/expenses "" 201 -H "X-User-Id: ${USER_ID}" -F "expenseDate=${TODAY}" -F "amount=30.00" -F "notes=Tire repair"
EXP_1="$(jq -r '.expenseId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$EXP_1" ] || cv_fail "failed recording expense 1" $LINENO
EXPENSE_IDS+=("$EXP_1")

cv_http POST /api/expenses "" 201 -H "X-User-Id: ${USER_ID}" -F "expenseDate=${TODAY}" -F "amount=20.00" -F "notes=Chain lube"
EXP_2="$(jq -r '.expenseId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$EXP_2" ] || cv_fail "failed recording expense 2" $LINENO
EXPENSE_IDS+=("$EXP_2")

cv_http POST /api/expenses "" 201 -H "X-User-Id: ${USER_ID}" -F "expenseDate=${TODAY}" -F "amount=200.00" -F "notes=New helmet (will delete)"
EXP_3="$(jq -r '.expenseId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$EXP_3" ] || cv_fail "failed recording expense 3" $LINENO

cv_prereq "Delete expense 3 (200.00)" $LINENO
cv_http DELETE "/api/expenses/${EXP_3}" "" 204 -H "X-User-Id: ${USER_ID}"

# When
cv_step When "Rider loads the dashboard (GET /api/dashboard)" $LINENO
cv_http GET /api/dashboard "" 200 -H "X-User-Id: ${USER_ID}"
DASH_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "Net expense equals non-deleted manual expenses (50) minus oil savings (75), resulting in -25" $LINENO
MANUAL_EXP="$(jq -r '.totals.expenseSummary.totalManualExpenses' <<<"$DASH_BODY")"
num_close "$MANUAL_EXP" "50.00" || cv_fail "expected totalManualExpenses=50.00 (30 + 20, excluding deleted 200) got ${MANUAL_EXP}" $LINENO

OIL_SAVINGS="$(jq -r '.totals.expenseSummary.oilChangeSavings' <<<"$DASH_BODY")"
num_close "$OIL_SAVINGS" "75.00" || cv_fail "expected oilChangeSavings=75.00 got ${OIL_SAVINGS}" $LINENO

NET_EXP="$(jq -r '.totals.expenseSummary.netExpenses' <<<"$DASH_BODY")"
num_close "$NET_EXP" "-25.00" || cv_fail "expected netExpenses=-25.00 (50 - 75) got ${NET_EXP}" $LINENO

# Verify net expense is strictly negative
awk -v n="$NET_EXP" 'BEGIN{exit !(n < 0)}' || cv_fail "expected netExpenses to be negative, got ${NET_EXP}" $LINENO

# Cleanup
cv_step Cleanup "Delete recorded rides and non-deleted expenses" $LINENO
for rid in "${RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/${rid}" "" -H "X-User-Id: ${USER_ID}" || true
done
for eid in "${EXPENSE_IDS[@]}"; do
  cv_http DELETE "/api/expenses/${eid}" "" -H "X-User-Id: ${USER_ID}" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_62594327_15"
