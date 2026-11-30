#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_47116433_13"
SUFFIX="$(date +%s%N)"
RIDER_NAME="cv-rider-13-${SUFFIX}"
RIDER_PIN="4711"
TODAY="$(date -u +%Y-%m-%d)"
YEAR="$(date -u +%Y)"
RIDE_1_ID=""
RIDE_2_ID=""
WORK="${TMPDIR:-/tmp}/cv_${CASE_ID}_$$"
mkdir -p "$WORK"

check_num_close() {
  local json="$1" expr="$2" expected="$3" tol="${4:-0.01}"
  printf '%s' "$json" | jq -e --argjson exp "$expected" --argjson tol "$tol" "($expr) != null and ((($expr) - \$exp) | fabs) <= \$tol" >/dev/null
}

# Given
cv_step Given "rider signs up and configures averageCarMpg, mileageRateCents, and yearlyGoalMiles" $LINENO
cv_prereq "sign up and identify rider" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 201
RIDER_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')
[ -n "$RIDER_ID" ] || cv_fail "expected userId in signup response got: $CV_HTTP_BODY" $LINENO
cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 200
[ "$(printf '%s' "$CV_HTTP_BODY" | jq -r '.authorized')" = "true" ] || cv_fail "expected identify authorized=true" $LINENO
AUTH=(-H "X-User-Id: ${RIDER_ID}")

cv_prereq "save initial settings: averageCarMpg=25, mileageRateCents=60, yearlyGoalMiles=1500" $LINENO
INIT_SETTINGS='{"averageCarMpg":25.0,"mileageRateCents":60.0,"yearlyGoalMiles":1500.0}'
cv_http PUT /api/users/me/settings "$INIT_SETTINGS" 200 "${AUTH[@]}"

# When
cv_step When "rider creates ride 1 under initial settings, updates settings, then creates ride 2" $LINENO
cv_prereq "create ride 1 (50 miles, 4.00 gas price)" $LINENO
RIDE_1_PAYLOAD="$(jq -nc --arg dt "${TODAY}T08:00:00" '{rideDateTimeLocal:$dt,miles:50.0,gasPricePerGallon:4.00,note:"Ride 1 snapshot check"}')"
cv_http POST /api/rides "$RIDE_1_PAYLOAD" 201 "${AUTH[@]}"
RIDE_1_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId // empty')"
[ -n "$RIDE_1_ID" ] || cv_fail "expected rideId for ride 1 got: $CV_HTTP_BODY" $LINENO

cv_prereq "update settings to new values: averageCarMpg=50, mileageRateCents=100, yearlyGoalMiles=3000" $LINENO
UPDATED_SETTINGS='{"averageCarMpg":50.0,"mileageRateCents":100.0,"yearlyGoalMiles":3000.0}'
cv_http PUT /api/users/me/settings "$UPDATED_SETTINGS" 200 "${AUTH[@]}"

cv_prereq "create ride 2 (10 miles, 4.00 gas price)" $LINENO
RIDE_2_PAYLOAD="$(jq -nc --arg dt "${TODAY}T12:00:00" '{rideDateTimeLocal:$dt,miles:10.0,gasPricePerGallon:4.00,note:"Ride 2 snapshot check"}')"
cv_http POST /api/rides "$RIDE_2_PAYLOAD" 201 "${AUTH[@]}"
RIDE_2_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId // empty')"
[ -n "$RIDE_2_ID" ] || cv_fail "expected rideId for ride 2 got: $CV_HTTP_BODY" $LINENO

# Then
cv_step Then "exported rides contain captured settings snapshots and calculations use the snapshot values" $LINENO
cv_prereq "download ride history export ZIP" $LINENO
EXPORT_STATUS="$(curl -sS "${AUTH[@]}" -D "$WORK/headers.txt" -o "$WORK/export.zip" -w '%{http_code}' "$BASE_URL/api/exports/rides" || echo 000)"
cv_http GET "$BASE_URL/api/exports/rides" "$EXPORT_STATUS"
[ "$EXPORT_STATUS" = "200" ] || cv_fail "expected 200 from GET /api/exports/rides got $EXPORT_STATUS" $LINENO

unzip -p "$WORK/export.zip" "${YEAR}.csv" | tr -d '\r' > "$WORK/${YEAR}.csv"
[ -s "$WORK/${YEAR}.csv" ] || cv_fail "expected non-empty ${YEAR}.csv in export ZIP" $LINENO

cv_prereq "verify ride 1 kept captured snapshot: MPG=25, rate=60, goal=1500" $LINENO
RIDE_1_ROW="$(grep "${TODAY}T08:00:00" "$WORK/${YEAR}.csv" | head -1)"
[ -n "$RIDE_1_ROW" ] || cv_fail "ride 1 row not found in ${YEAR}.csv" $LINENO
R1_MPG="$(printf '%s' "$RIDE_1_ROW" | awk -F',' '{print $17}')"
R1_RATE="$(printf '%s' "$RIDE_1_ROW" | awk -F',' '{print $18}')"
R1_GOAL="$(printf '%s' "$RIDE_1_ROW" | awk -F',' '{print $19}')"
[ "$R1_MPG" = "25" ] || cv_fail "expected ride 1 SnapshotAverageCarMpg=25 got '$R1_MPG'" $LINENO
[ "$R1_RATE" = "60" ] || cv_fail "expected ride 1 SnapshotMileageRateCents=60 got '$R1_RATE'" $LINENO
[ "$R1_GOAL" = "1500" ] || cv_fail "expected ride 1 SnapshotYearlyGoalMiles=1500 got '$R1_GOAL'" $LINENO

cv_prereq "verify ride 2 captured current snapshot: MPG=50, rate=100, goal=3000" $LINENO
RIDE_2_ROW="$(grep "${TODAY}T12:00:00" "$WORK/${YEAR}.csv" | head -1)"
[ -n "$RIDE_2_ROW" ] || cv_fail "ride 2 row not found in ${YEAR}.csv" $LINENO
R2_MPG="$(printf '%s' "$RIDE_2_ROW" | awk -F',' '{print $17}')"
R2_RATE="$(printf '%s' "$RIDE_2_ROW" | awk -F',' '{print $18}')"
R2_GOAL="$(printf '%s' "$RIDE_2_ROW" | awk -F',' '{print $19}')"
[ "$R2_MPG" = "50" ] || cv_fail "expected ride 2 SnapshotAverageCarMpg=50 got '$R2_MPG'" $LINENO
[ "$R2_RATE" = "100" ] || cv_fail "expected ride 2 SnapshotMileageRateCents=100 got '$R2_RATE'" $LINENO
[ "$R2_GOAL" = "3000" ] || cv_fail "expected ride 2 SnapshotYearlyGoalMiles=3000 got '$R2_GOAL'" $LINENO

cv_prereq "verify dashboard calculations use per-ride snapshot values" $LINENO
cv_http GET /api/dashboard/advanced "" 200 "${AUTH[@]}"
DASH_BODY="$CV_HTTP_BODY"
# Ride 1: 50 miles / 25 mpg = 2.00 gal; fuel cost avoided = 2.00 * 4.00 = $8.00; mileage rate savings = 50 * 60 = $3000
# Ride 2: 10 miles / 50 mpg = 0.20 gal; fuel cost avoided = 0.20 * 4.00 = $0.80; mileage rate savings = 10 * 100 = $1000
# Total gallonsSaved = 2.20
# Total fuelCostAvoided = 8.80
# Total mileageRateSavings = 4000.00
check_num_close "$DASH_BODY" ".savingsWindows.allTime.gallonsSaved" 2.20 0.01 \
  || cv_fail "expected allTime.gallonsSaved=2.20 got $(printf '%s' "$DASH_BODY" | jq -r '.savingsWindows.allTime.gallonsSaved')" $LINENO
check_num_close "$DASH_BODY" ".savingsWindows.allTime.fuelCostAvoided" 8.80 0.01 \
  || cv_fail "expected allTime.fuelCostAvoided=8.80 got $(printf '%s' "$DASH_BODY" | jq -r '.savingsWindows.allTime.fuelCostAvoided')" $LINENO
check_num_close "$DASH_BODY" ".savingsWindows.allTime.mileageRateSavings" 4000.00 0.01 \
  || cv_fail "expected allTime.mileageRateSavings=4000.00 got $(printf '%s' "$DASH_BODY" | jq -r '.savingsWindows.allTime.mileageRateSavings')" $LINENO

# Cleanup
cv_step Cleanup "delete created rides and clean up temporary directory" $LINENO
if [ -n "$RIDE_1_ID" ]; then
  cv_http DELETE "/api/rides/${RIDE_1_ID}" "" 200 "${AUTH[@]}" || true
fi
if [ -n "$RIDE_2_ID" ]; then
  cv_http DELETE "/api/rides/${RIDE_2_ID}" "" 200 "${AUTH[@]}" || true
fi
rm -rf "$WORK"

echo "CODEVALID_TEST_ASSERTION_OK:api_47116433_13"
