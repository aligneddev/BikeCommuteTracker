#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case api_62594327_12: Oil-change savings equal completed 3,000-mile intervals
# times oil change price. At 4,500 miles -> 1x, at 2,999 -> 0x, at 6,000 -> 2x.
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)-$$"
TODAY="$(date -u +%Y-%m-%d)"
OIL_PRICE=50.00

RIDER_A_RIDES=()
RIDER_B_RIDES=()
RIDER_C_RIDES=()

num_close() {
  local val="$1" exp="$2" tol="${3:-0.01}"
  awk -v v="$val" -v e="$exp" -v t="$tol" 'BEGIN{d=v-e; if(d<0)d=-d; exit !(d<=t)}'
}

LAST_UID=""

signup_and_configure() {
  local name="$1"
  cv_http POST /api/users/signup "{\"name\":\"${name}\",\"pin\":\"4821\"}" 201
  LAST_UID="$(jq -r '.userId // empty' <<<"$CV_HTTP_BODY")"
  [ -n "$LAST_UID" ] || cv_fail "signup failed to return userId for ${name}" $LINENO
  cv_http POST /api/users/identify "{\"name\":\"${name}\",\"pin\":\"4821\"}" 200
  cv_http PUT /api/users/me/settings "{\"oilChangePrice\":${OIL_PRICE}}" 200 -H "X-User-Id: ${LAST_UID}"
}

# Given
cv_step Given "Riders with oil change price set at 4,500 miles, 2,999 miles, and 6,000 miles" $LINENO

cv_prereq "Setup Rider A (4,500 lifetime miles = 22x200 + 1x100)" $LINENO
signup_and_configure "oil-4500-${SUFFIX}"
RIDER_A_ID="$LAST_UID"
for i in $(seq 1 22); do
  cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${TODAY}T08:00:00\",\"miles\":200,\"weatherUserOverridden\":false}" 201 -H "X-User-Id: ${RIDER_A_ID}"
  rid="$(jq -r '.rideId // empty' <<<"$CV_HTTP_BODY")"
  [ -n "$rid" ] || cv_fail "failed recording ride ${i} for rider A" $LINENO
  RIDER_A_RIDES+=("$rid")
done
cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${TODAY}T08:00:00\",\"miles\":100,\"weatherUserOverridden\":false}" 201 -H "X-User-Id: ${RIDER_A_ID}"
RIDER_A_RIDES+=("$(jq -r '.rideId' <<<"$CV_HTTP_BODY")")

cv_prereq "Setup Rider B (2,999 lifetime miles = 14x200 + 1x199)" $LINENO
signup_and_configure "oil-2999-${SUFFIX}"
RIDER_B_ID="$LAST_UID"
for i in $(seq 1 14); do
  cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${TODAY}T08:00:00\",\"miles\":200,\"weatherUserOverridden\":false}" 201 -H "X-User-Id: ${RIDER_B_ID}"
  rid="$(jq -r '.rideId // empty' <<<"$CV_HTTP_BODY")"
  [ -n "$rid" ] || cv_fail "failed recording ride ${i} for rider B" $LINENO
  RIDER_B_RIDES+=("$rid")
done
cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${TODAY}T08:00:00\",\"miles\":199,\"weatherUserOverridden\":false}" 201 -H "X-User-Id: ${RIDER_B_ID}"
RIDER_B_RIDES+=("$(jq -r '.rideId' <<<"$CV_HTTP_BODY")")

cv_prereq "Setup Rider C (6,000 lifetime miles = 30x200)" $LINENO
signup_and_configure "oil-6000-${SUFFIX}"
RIDER_C_ID="$LAST_UID"
for i in $(seq 1 30); do
  cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${TODAY}T08:00:00\",\"miles\":200,\"weatherUserOverridden\":false}" 201 -H "X-User-Id: ${RIDER_C_ID}"
  rid="$(jq -r '.rideId // empty' <<<"$CV_HTTP_BODY")"
  [ -n "$rid" ] || cv_fail "failed recording ride ${i} for rider C" $LINENO
  RIDER_C_RIDES+=("$rid")
done

# When
cv_step When "Riders load the dashboard (GET /api/dashboard)" $LINENO
cv_http GET /api/dashboard "" 200 -H "X-User-Id: ${RIDER_A_ID}"
DASH_A="$CV_HTTP_BODY"

cv_http GET /api/dashboard "" 200 -H "X-User-Id: ${RIDER_B_ID}"
DASH_B="$CV_HTTP_BODY"

cv_http GET /api/dashboard "" 200 -H "X-User-Id: ${RIDER_C_ID}"
DASH_C="$CV_HTTP_BODY"

# Then
cv_step Then "Oil-change savings equal completed 3,000-mile intervals times price" $LINENO
# Rider A: 4500 miles -> 1 interval -> 1 * 50.00 = 50.00
num_close "$(jq -r '.totals.allTimeMiles.miles' <<<"$DASH_A")" "4500" || cv_fail "expected Rider A miles 4500" $LINENO
[ "$(jq -r '.totals.expenseSummary.oilChangeIntervalCount' <<<"$DASH_A")" = "1" ] || cv_fail "expected Rider A intervalCount=1" $LINENO
num_close "$(jq -r '.totals.expenseSummary.oilChangeSavings' <<<"$DASH_A")" "50.00" || cv_fail "expected Rider A oilChangeSavings=50.00" $LINENO

# Rider B: 2999 miles -> 0 intervals -> 0 savings
num_close "$(jq -r '.totals.allTimeMiles.miles' <<<"$DASH_B")" "2999" || cv_fail "expected Rider B miles 2999" $LINENO
[ "$(jq -r '.totals.expenseSummary.oilChangeIntervalCount' <<<"$DASH_B")" = "0" ] || cv_fail "expected Rider B intervalCount=0" $LINENO
num_close "$(jq -r '.totals.expenseSummary.oilChangeSavings' <<<"$DASH_B")" "0" || cv_fail "expected Rider B oilChangeSavings=0" $LINENO

# Rider C: 6000 miles -> 2 intervals -> 2 * 50.00 = 100.00
num_close "$(jq -r '.totals.allTimeMiles.miles' <<<"$DASH_C")" "6000" || cv_fail "expected Rider C miles 6000" $LINENO
[ "$(jq -r '.totals.expenseSummary.oilChangeIntervalCount' <<<"$DASH_C")" = "2" ] || cv_fail "expected Rider C intervalCount=2" $LINENO
num_close "$(jq -r '.totals.expenseSummary.oilChangeSavings' <<<"$DASH_C")" "100.00" || cv_fail "expected Rider C oilChangeSavings=100.00" $LINENO

# Figure is shown alongside moneySaved in dashboard totals
jq -e '.totals | has("moneySaved") and has("expenseSummary")' >/dev/null <<<"$DASH_A" \
  || cv_fail "expected expenseSummary and moneySaved alongside each other in totals" $LINENO

# Cleanup
cv_step Cleanup "Delete recorded rides" $LINENO
for rid in "${RIDER_A_RIDES[@]}"; do cv_http DELETE "/api/rides/${rid}" "" -H "X-User-Id: ${RIDER_A_ID}" || true; done
for rid in "${RIDER_B_RIDES[@]}"; do cv_http DELETE "/api/rides/${rid}" "" -H "X-User-Id: ${RIDER_B_ID}" || true; done
for rid in "${RIDER_C_RIDES[@]}"; do cv_http DELETE "/api/rides/${rid}" "" -H "X-User-Id: ${RIDER_C_ID}" || true; done

echo "CODEVALID_TEST_ASSERTION_OK:api_62594327_12"
