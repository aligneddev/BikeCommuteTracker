#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case api_62594327_4: Miles totals still show when MPG, mileage rate and oil price are missing.
# A rider has rides but no MPG, mileage rate or oil change price set, and some rides lack
# temperature or duration. The three miles totals are still returned correctly from the rider's
# own rides. Affected savings and average metrics handle missing data gracefully, and the page succeeds.
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)-$$"
RIDER_NAME="missing-data-${SUFFIX}"
OTHER_NAME="missing-other-${SUFFIX}"
PIN="4821"

RIDER_ID=""
OTHER_ID=""
RIDER_RIDES=()
OTHER_RIDES=()

num_close() {
  local val="$1" exp="$2" tol="${3:-0.05}"
  awk -v v="$val" -v e="$exp" -v t="$tol" 'BEGIN{d=v-e; if(d<0)d=-d; exit !(d<=t)}'
}

# Given
cv_step Given "Rider with rides but no MPG, mileage rate or oil price, and rides with missing duration/temp; plus other rider" $LINENO

cv_prereq "Sign up and sign in rider" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${PIN}\"}" 201
RIDER_ID="$(jq -r '.userId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$RIDER_ID" ] || cv_fail "expected userId for rider" $LINENO

cv_http POST /api/users/identify "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${PIN}\"}" 200

cv_prereq "Verify settings has no MPG, mileage rate, or oil price configured" $LINENO
cv_http GET /api/users/me/settings "" 200 -H "X-User-Id: ${RIDER_ID}"
SETTINGS_MPG="$(jq -r '.settings.averageCarMpg' <<<"$CV_HTTP_BODY")"
SETTINGS_RATE="$(jq -r '.settings.mileageRateCents' <<<"$CV_HTTP_BODY")"
SETTINGS_OIL="$(jq -r '.settings.oilChangePrice' <<<"$CV_HTTP_BODY")"
[ "$SETTINGS_MPG" = "null" ] || cv_fail "expected averageCarMpg null, got ${SETTINGS_MPG}" $LINENO
[ "$SETTINGS_RATE" = "null" ] || cv_fail "expected mileageRateCents null, got ${SETTINGS_RATE}" $LINENO
[ "$SETTINGS_OIL" = "null" ] || cv_fail "expected oilChangePrice null, got ${SETTINGS_OIL}" $LINENO

cv_prereq "Sign up and sign in other rider" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${OTHER_NAME}\",\"pin\":\"${PIN}\"}" 201
OTHER_ID="$(jq -r '.userId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$OTHER_ID" ] || cv_fail "expected userId for other rider" $LINENO
cv_http POST /api/users/identify "{\"name\":\"${OTHER_NAME}\",\"pin\":\"${PIN}\"}" 200

YEAR="$(date +%Y)"
MONTH="$(date +%m)"
PREV_YEAR=$((YEAR - 1))

cv_prereq "Record rider rides: some with duration/temperature, some without" $LINENO
# Ride 1: current month, 10.0 mi, 30 min duration, 70 deg F temperature
cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${YEAR}-${MONTH}-01T08:00:00\",\"miles\":10.0,\"rideMinutes\":30,\"temperature\":70.0,\"weatherUserOverridden\":true}" 201 -H "X-User-Id: ${RIDER_ID}"
RIDER_RIDES+=("$(jq -r '.rideId' <<<"$CV_HTTP_BODY")")

# Ride 2: current month, 5.0 mi, no duration, no temperature
cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${YEAR}-${MONTH}-01T17:00:00\",\"miles\":5.0,\"weatherUserOverridden\":true}" 201 -H "X-User-Id: ${RIDER_ID}"
RIDER_RIDES+=("$(jq -r '.rideId' <<<"$CV_HTTP_BODY")")

EXP_MONTH_MILES="15.00"
EXP_MONTH_COUNT="2"

if [ "$MONTH" != "01" ]; then
  # Ride 3: earlier this year, 15.0 mi, no duration, 50 deg F temperature
  cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${YEAR}-01-10T10:00:00\",\"miles\":15.0,\"temperature\":50.0,\"weatherUserOverridden\":true}" 201 -H "X-User-Id: ${RIDER_ID}"
  RIDER_RIDES+=("$(jq -r '.rideId' <<<"$CV_HTTP_BODY")")
  EXP_YTD_MILES="30.00"
  EXP_YTD_COUNT="3"
  EXP_TEMP="60.0"
  EXP_MISSING_DURATION="2"
  EXP_MISSING_TEMP="2"
else
  EXP_YTD_MILES="15.00"
  EXP_YTD_COUNT="2"
  EXP_TEMP="70.0"
  EXP_MISSING_DURATION="1"
  EXP_MISSING_TEMP="2"
fi

# Ride 4: previous year, 20.0 mi, 60 min duration, no temperature
cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${PREV_YEAR}-07-15T09:00:00\",\"miles\":20.0,\"rideMinutes\":60,\"weatherUserOverridden\":true}" 201 -H "X-User-Id: ${RIDER_ID}"
RIDER_RIDES+=("$(jq -r '.rideId' <<<"$CV_HTTP_BODY")")

EXP_ALL_MILES="$(awk -v y="$EXP_YTD_MILES" 'BEGIN{printf "%.2f", y + 20.0}')"
EXP_ALL_COUNT="${#RIDER_RIDES[@]}"
EXP_TOTAL_MINUTES="90"
EXP_AVG_MINUTES="45.0"
EXP_AVG_MILES="$(awk -v a="$EXP_ALL_MILES" -v c="$EXP_ALL_COUNT" 'BEGIN{printf "%.1f", a / c}')"

cv_prereq "Record other rider rides (must not be counted in rider totals)" $LINENO
cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${YEAR}-${MONTH}-01T09:00:00\",\"miles\":40.0,\"rideMinutes\":100,\"temperature\":65.0,\"weatherUserOverridden\":true}" 201 -H "X-User-Id: ${OTHER_ID}"
OTHER_RIDES+=("$(jq -r '.rideId' <<<"$CV_HTTP_BODY")")
cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${PREV_YEAR}-05-05T09:00:00\",\"miles\":60.0,\"weatherUserOverridden\":true}" 201 -H "X-User-Id: ${OTHER_ID}"
OTHER_RIDES+=("$(jq -r '.rideId' <<<"$CV_HTTP_BODY")")

# When
cv_step When "Rider requests the dashboard (GET /api/dashboard)" $LINENO
cv_http GET /api/dashboard "" 200 -H "X-User-Id: ${RIDER_ID}"
DASH_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "Dashboard returns correct miles totals from rider's own rides, degraded savings, and accurate indicators" $LINENO

# 1. Three miles totals are correctly returned from rider's own rides
ACT_MONTH_MILES="$(jq -r '.totals.currentMonthMiles.miles' <<<"$DASH_BODY")"
num_close "$ACT_MONTH_MILES" "$EXP_MONTH_MILES" || cv_fail "expected currentMonthMiles=${EXP_MONTH_MILES}, got ${ACT_MONTH_MILES}" $LINENO

ACT_MONTH_COUNT="$(jq -r '.totals.currentMonthMiles.rideCount' <<<"$DASH_BODY")"
[ "$ACT_MONTH_COUNT" = "$EXP_MONTH_COUNT" ] || cv_fail "expected currentMonth rideCount=${EXP_MONTH_COUNT}, got ${ACT_MONTH_COUNT}" $LINENO

ACT_YTD_MILES="$(jq -r '.totals.yearToDateMiles.miles' <<<"$DASH_BODY")"
num_close "$ACT_YTD_MILES" "$EXP_YTD_MILES" || cv_fail "expected yearToDateMiles=${EXP_YTD_MILES}, got ${ACT_YTD_MILES}" $LINENO

ACT_YTD_COUNT="$(jq -r '.totals.yearToDateMiles.rideCount' <<<"$DASH_BODY")"
[ "$ACT_YTD_COUNT" = "$EXP_YTD_COUNT" ] || cv_fail "expected yearToDate rideCount=${EXP_YTD_COUNT}, got ${ACT_YTD_COUNT}" $LINENO

ACT_ALL_MILES="$(jq -r '.totals.allTimeMiles.miles' <<<"$DASH_BODY")"
num_close "$ACT_ALL_MILES" "$EXP_ALL_MILES" || cv_fail "expected allTimeMiles=${EXP_ALL_MILES}, got ${ACT_ALL_MILES}" $LINENO

ACT_ALL_COUNT="$(jq -r '.totals.allTimeMiles.rideCount' <<<"$DASH_BODY")"
[ "$ACT_ALL_COUNT" = "$EXP_ALL_COUNT" ] || cv_fail "expected allTime rideCount=${EXP_ALL_COUNT}, got ${ACT_ALL_COUNT}" $LINENO

# 2. Split savings lines are separate and never merged (no combinedSavings), null when rate/MPG missing
jq -e '.totals.moneySaved | has("mileageRateSavings") and has("fuelCostAvoided")' >/dev/null <<<"$DASH_BODY" \
  || cv_fail "expected moneySaved to contain separate mileageRateSavings and fuelCostAvoided" $LINENO

jq -e '.totals.moneySaved | has("combinedSavings") | not' >/dev/null <<<"$DASH_BODY" \
  || cv_fail "expected combinedSavings to be removed from moneySaved contract" $LINENO

RATE_SAVINGS="$(jq -r '.totals.moneySaved.mileageRateSavings' <<<"$DASH_BODY")"
[ "$RATE_SAVINGS" = "null" ] || cv_fail "expected mileageRateSavings null when rate not configured, got ${RATE_SAVINGS}" $LINENO

FUEL_SAVINGS="$(jq -r '.totals.moneySaved.fuelCostAvoided' <<<"$DASH_BODY")"
[ "$FUEL_SAVINGS" = "null" ] || cv_fail "expected fuelCostAvoided null when MPG not configured, got ${FUEL_SAVINGS}" $LINENO

# 3. Oil change savings are null/unavailable when oil change price is not set
OIL_SAVINGS="$(jq -r '.totals.expenseSummary.oilChangeSavings' <<<"$DASH_BODY")"
[ "$OIL_SAVINGS" = "null" ] || cv_fail "expected oilChangeSavings null when price not configured, got ${OIL_SAVINGS}" $LINENO

NET_EXPENSES="$(jq -r '.totals.expenseSummary.netExpenses' <<<"$DASH_BODY")"
[ "$NET_EXPENSES" = "null" ] || cv_fail "expected netExpenses null when oilChangeSavings unavailable, got ${NET_EXPENSES}" $LINENO

# 4. Total riding time sums only rides with duration
ACT_TOTAL_MINUTES="$(jq -r '.totals.totalRideMinutes' <<<"$DASH_BODY")"
[ "$ACT_TOTAL_MINUTES" = "$EXP_TOTAL_MINUTES" ] || cv_fail "expected totalRideMinutes=${EXP_TOTAL_MINUTES}, got ${ACT_TOTAL_MINUTES}" $LINENO

# 5. Missing data indicators flag incomplete fields
ACT_MISSING_DURATION="$(jq -r '.missingData.ridesMissingDuration' <<<"$DASH_BODY")"
[ "$ACT_MISSING_DURATION" = "$EXP_MISSING_DURATION" ] || cv_fail "expected ridesMissingDuration=${EXP_MISSING_DURATION}, got ${ACT_MISSING_DURATION}" $LINENO

ACT_MISSING_TEMP="$(jq -r '.missingData.ridesMissingTemperature' <<<"$DASH_BODY")"
[ "$ACT_MISSING_TEMP" = "$EXP_MISSING_TEMP" ] || cv_fail "expected ridesMissingTemperature=${EXP_MISSING_TEMP}, got ${ACT_MISSING_TEMP}" $LINENO

ACT_MISSING_SNAPSHOT="$(jq -r '.missingData.ridesMissingSavingsSnapshot' <<<"$DASH_BODY")"
[ "$ACT_MISSING_SNAPSHOT" = "$EXP_ALL_COUNT" ] || cv_fail "expected ridesMissingSavingsSnapshot=${EXP_ALL_COUNT}, got ${ACT_MISSING_SNAPSHOT}" $LINENO

# 6. Averages use only rides with required data
ACT_AVG_TEMP="$(jq -r '.averages.averageTemperature' <<<"$DASH_BODY")"
num_close "$ACT_AVG_TEMP" "$EXP_TEMP" || cv_fail "expected averageTemperature=${EXP_TEMP}, got ${ACT_AVG_TEMP}" $LINENO

ACT_AVG_MINUTES="$(jq -r '.averages.averageRideMinutes' <<<"$DASH_BODY")"
num_close "$ACT_AVG_MINUTES" "$EXP_AVG_MINUTES" || cv_fail "expected averageRideMinutes=${EXP_AVG_MINUTES}, got ${ACT_AVG_MINUTES}" $LINENO

ACT_AVG_MILES="$(jq -r '.averages.averageMilesPerRide' <<<"$DASH_BODY")"
num_close "$ACT_AVG_MILES" "$EXP_AVG_MILES" || cv_fail "expected averageMilesPerRide=${EXP_AVG_MILES}, got ${ACT_AVG_MILES}" $LINENO

# Cleanup
cv_step Cleanup "Delete recorded rides" $LINENO
for rid in "${RIDER_RIDES[@]}"; do
  [ -n "$rid" ] && [ "$rid" != "null" ] && cv_http DELETE "/api/rides/${rid}" "" -H "X-User-Id: ${RIDER_ID}" || true
done
for rid in "${OTHER_RIDES[@]}"; do
  [ -n "$rid" ] && [ "$rid" != "null" ] && cv_http DELETE "/api/rides/${rid}" "" -H "X-User-Id: ${OTHER_ID}" || true
done

echo "CODEVALID_TEST_ASSERTION_OK:api_62594327_4"
