#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case api_62594327_6: Mileage rate savings and fuel cost avoided appear as separate
# values that are never merged, with no combinedSavings value. Both appear even when zero.
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)-$$"
RIDER_NAME="split-sav-${SUFFIX}"
RIDER_PIN="4821"
USER_ID=""
RIDE_ID=""

num_close() {
  local val="$1" exp="$2" tol="${3:-0.01}"
  awk -v v="$val" -v e="$exp" -v t="$tol" 'BEGIN{d=v-e; if(d<0)d=-d; exit !(d<=t)}'
}

# Given
cv_step Given "Rider with mileage rate, MPG, and a recorded ride" $LINENO
cv_prereq "Sign up rider" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}"
[ "$CV_HTTP_STATUS" = "201" ] || cv_fail "expected 201 from signup got $CV_HTTP_STATUS" $LINENO
USER_ID="$(jq -r '.userId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$USER_ID" ] || cv_fail "expected userId in signup response" $LINENO

cv_prereq "Sign in rider" $LINENO
cv_http POST /api/users/identify "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 200

cv_prereq "Configure rider settings with mileageRateCents=67 and averageCarMpg=25" $LINENO
cv_http PUT /api/users/me/settings '{"mileageRateCents":67,"averageCarMpg":25}' 200 -H "X-User-Id: ${USER_ID}"

TODAY="$(date -u +%Y-%m-%d)"
cv_prereq "Record a 10-mile ride with gas price 3.50/gal" $LINENO
cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${TODAY}T08:00:00\",\"miles\":10.0,\"rideMinutes\":30,\"gasPricePerGallon\":3.50,\"weatherUserOverridden\":false}" 201 -H "X-User-Id: ${USER_ID}"
RIDE_ID="$(jq -r '.rideId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$RIDE_ID" ] || cv_fail "expected rideId from record ride" $LINENO

# When
cv_step When "Rider loads the dashboard (GET /api/dashboard)" $LINENO
cv_http GET /api/dashboard "" 200 -H "X-User-Id: ${USER_ID}"
DASH_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "moneySaved returns separate mileageRateSavings and fuelCostAvoided with no combinedSavings" $LINENO
jq -e '.totals.moneySaved | has("mileageRateSavings") and has("fuelCostAvoided")' >/dev/null <<<"$DASH_BODY" \
  || cv_fail "expected split fields mileageRateSavings and fuelCostAvoided in moneySaved" $LINENO

jq -e '.totals.moneySaved | has("combinedSavings") | not' >/dev/null <<<"$DASH_BODY" \
  || cv_fail "expected combinedSavings to be removed from moneySaved contract" $LINENO

RATE_SAVINGS="$(jq -r '.totals.moneySaved.mileageRateSavings' <<<"$DASH_BODY")"
[ -n "$RATE_SAVINGS" ] && [ "$RATE_SAVINGS" != "null" ] || cv_fail "expected non-null mileageRateSavings" $LINENO
num_close "$RATE_SAVINGS" "670.00" || cv_fail "expected mileageRateSavings=670.00 (10 mi * 67) got ${RATE_SAVINGS}" $LINENO

FUEL_SAVINGS="$(jq -r '.totals.moneySaved.fuelCostAvoided' <<<"$DASH_BODY")"
[ -n "$FUEL_SAVINGS" ] && [ "$FUEL_SAVINGS" != "null" ] || cv_fail "expected non-null fuelCostAvoided" $LINENO
num_close "$FUEL_SAVINGS" "1.40" || cv_fail "expected fuelCostAvoided=1.40 (10/25 * 3.50) got ${FUEL_SAVINGS}" $LINENO

# Cleanup
cv_step Cleanup "Delete recorded ride" $LINENO
if [ -n "$RIDE_ID" ] && [ -n "$USER_ID" ]; then
  cv_http DELETE "/api/rides/${RIDE_ID}" "" -H "X-User-Id: ${USER_ID}" || true
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_62594327_6"
