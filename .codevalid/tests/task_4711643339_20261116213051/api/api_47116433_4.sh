#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_47116433_4"
SUFFIX="$(date +%s%N)"
RIDER_A_NAME="cv-rider-4a-${SUFFIX}"
RIDER_A_PIN="4711"
RIDER_B_NAME="cv-rider-4b-${SUFFIX}"
RIDER_B_PIN="5822"

OIL_CHANGE_PRICE_A_INITIAL=50.00
OIL_CHANGE_PRICE_A_UPDATED=75.50
OIL_CHANGE_PRICE_B=85.00

# Given
cv_step Given "two riders have saved settings profiles with distinct values" $LINENO
cv_prereq "sign up and identify rider A" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_A_NAME" --arg p "$RIDER_A_PIN" '{name:$n,pin:$p}')" 201
RIDER_A_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')
[ -n "$RIDER_A_ID" ] || cv_fail "expected userId for rider A got: $CV_HTTP_BODY" $LINENO
cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_A_NAME" --arg p "$RIDER_A_PIN" '{name:$n,pin:$p}')" 200
[ "$(printf '%s' "$CV_HTTP_BODY" | jq -r '.authorized')" = "true" ] || cv_fail "expected rider A authorized=true" $LINENO
AUTH_A=(-H "X-User-Id: ${RIDER_A_ID}")

cv_prereq "sign up and identify rider B" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_B_NAME" --arg p "$RIDER_B_PIN" '{name:$n,pin:$p}')" 201
RIDER_B_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')
[ -n "$RIDER_B_ID" ] || cv_fail "expected userId for rider B got: $CV_HTTP_BODY" $LINENO
cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_B_NAME" --arg p "$RIDER_B_PIN" '{name:$n,pin:$p}')" 200
[ "$(printf '%s' "$CV_HTTP_BODY" | jq -r '.authorized')" = "true" ] || cv_fail "expected rider B authorized=true" $LINENO
AUTH_B=(-H "X-User-Id: ${RIDER_B_ID}")

cv_prereq "save rider A full initial settings profile" $LINENO
PAYLOAD_A=$(jq -nc --argjson op "$OIL_CHANGE_PRICE_A_INITIAL" --arg s "$SUFFIX" '{
  averageCarMpg: 28.5,
  yearlyGoalMiles: 2000,
  oilChangePrice: $op,
  mileageRateCents: 65.5,
  locationLabel: ("Rider A Home " + $s),
  latitude: 40.7128,
  longitude: -74.0060,
  gasGrade: "Premium",
  weatherApiKey: ("weather-key-a-" + $s),
  eiaGasApiKey: ("eia-key-a-" + $s)
}')
cv_http PUT /api/users/me/settings "$PAYLOAD_A" 200 "${AUTH_A[@]}"

cv_prereq "save rider B full initial settings profile with distinct values" $LINENO
PAYLOAD_B=$(jq -nc --argjson op "$OIL_CHANGE_PRICE_B" --arg s "$SUFFIX" '{
  averageCarMpg: 35.0,
  yearlyGoalMiles: 1500,
  oilChangePrice: $op,
  mileageRateCents: 58.0,
  locationLabel: ("Rider B Work " + $s),
  latitude: 37.7749,
  longitude: -122.4194,
  gasGrade: "Regular",
  weatherApiKey: ("weather-key-b-" + $s),
  eiaGasApiKey: ("eia-key-b-" + $s)
}')
cv_http PUT /api/users/me/settings "$PAYLOAD_B" 200 "${AUTH_B[@]}"

# When
cv_step When "rider A updates only the oil change price and saves" $LINENO
cv_http PUT /api/users/me/settings "$(jq -nc --argjson p "$OIL_CHANGE_PRICE_A_UPDATED" '{oilChangePrice:$p}')" 200 "${AUTH_A[@]}"

# Then
cv_step Then "all other saved fields for rider A keep previous values and rider B's settings are unaffected" $LINENO
cv_prereq "read back rider A settings" $LINENO
cv_http GET /api/users/me/settings "" 200 "${AUTH_A[@]}"
SA=$(printf '%s' "$CV_HTTP_BODY" | jq -c '.settings')

check_num_a() {
  local actual
  actual=$(printf '%s' "$SA" | jq -r --arg f "$1" '.[$f]')
  jq -en --argjson a "${actual:-null}" --argjson e "$2" '$a == $e' >/dev/null 2>&1
}

check_str_a() {
  local actual
  actual=$(printf '%s' "$SA" | jq -r --arg f "$1" '.[$f] // ""')
  [ "$actual" = "$2" ]
}

check_num_a oilChangePrice "$OIL_CHANGE_PRICE_A_UPDATED" || cv_fail "expected rider A oilChangePrice=${OIL_CHANGE_PRICE_A_UPDATED} got: $(printf '%s' "$SA" | jq -r '.oilChangePrice')" $LINENO
check_num_a averageCarMpg 28.5 || cv_fail "expected rider A averageCarMpg=28.5 got: $(printf '%s' "$SA" | jq -r '.averageCarMpg')" $LINENO
check_num_a yearlyGoalMiles 2000 || cv_fail "expected rider A yearlyGoalMiles=2000 got: $(printf '%s' "$SA" | jq -r '.yearlyGoalMiles')" $LINENO
check_num_a mileageRateCents 65.5 || cv_fail "expected rider A mileageRateCents=65.5 got: $(printf '%s' "$SA" | jq -r '.mileageRateCents')" $LINENO
check_num_a latitude 40.7128 || cv_fail "expected rider A latitude=40.7128 got: $(printf '%s' "$SA" | jq -r '.latitude')" $LINENO
check_num_a longitude -74.0060 || cv_fail "expected rider A longitude=-74.0060 got: $(printf '%s' "$SA" | jq -r '.longitude')" $LINENO
check_str_a locationLabel "Rider A Home ${SUFFIX}" || cv_fail "expected rider A locationLabel='Rider A Home ${SUFFIX}' got: $(printf '%s' "$SA" | jq -r '.locationLabel')" $LINENO
check_str_a gasGrade "Premium" || cv_fail "expected rider A gasGrade='Premium' got: $(printf '%s' "$SA" | jq -r '.gasGrade')" $LINENO
check_str_a weatherApiKey "weather-key-a-${SUFFIX}" || cv_fail "expected rider A weatherApiKey='weather-key-a-${SUFFIX}' got: $(printf '%s' "$SA" | jq -r '.weatherApiKey')" $LINENO
check_str_a eiaGasApiKey "eia-key-a-${SUFFIX}" || cv_fail "expected rider A eiaGasApiKey='eia-key-a-${SUFFIX}' got: $(printf '%s' "$SA" | jq -r '.eiaGasApiKey')" $LINENO

cv_prereq "read back rider B settings and verify untouched" $LINENO
cv_http GET /api/users/me/settings "" 200 "${AUTH_B[@]}"
SB=$(printf '%s' "$CV_HTTP_BODY" | jq -c '.settings')

check_num_b() {
  local actual
  actual=$(printf '%s' "$SB" | jq -r --arg f "$1" '.[$f]')
  jq -en --argjson a "${actual:-null}" --argjson e "$2" '$a == $e' >/dev/null 2>&1
}

check_str_b() {
  local actual
  actual=$(printf '%s' "$SB" | jq -r --arg f "$1" '.[$f] // ""')
  [ "$actual" = "$2" ]
}

check_num_b oilChangePrice "$OIL_CHANGE_PRICE_B" || cv_fail "expected rider B oilChangePrice=${OIL_CHANGE_PRICE_B} got: $(printf '%s' "$SB" | jq -r '.oilChangePrice')" $LINENO
check_num_b averageCarMpg 35.0 || cv_fail "expected rider B averageCarMpg=35.0 got: $(printf '%s' "$SB" | jq -r '.averageCarMpg')" $LINENO
check_num_b yearlyGoalMiles 1500 || cv_fail "expected rider B yearlyGoalMiles=1500 got: $(printf '%s' "$SB" | jq -r '.yearlyGoalMiles')" $LINENO
check_num_b mileageRateCents 58.0 || cv_fail "expected rider B mileageRateCents=58.0 got: $(printf '%s' "$SB" | jq -r '.mileageRateCents')" $LINENO
check_num_b latitude 37.7749 || cv_fail "expected rider B latitude=37.7749 got: $(printf '%s' "$SB" | jq -r '.latitude')" $LINENO
check_num_b longitude -122.4194 || cv_fail "expected rider B longitude=-122.4194 got: $(printf '%s' "$SB" | jq -r '.longitude')" $LINENO
check_str_b locationLabel "Rider B Work ${SUFFIX}" || cv_fail "expected rider B locationLabel='Rider B Work ${SUFFIX}' got: $(printf '%s' "$SB" | jq -r '.locationLabel')" $LINENO
check_str_b gasGrade "Regular" || cv_fail "expected rider B gasGrade='Regular' got: $(printf '%s' "$SB" | jq -r '.gasGrade')" $LINENO
check_str_b weatherApiKey "weather-key-b-${SUFFIX}" || cv_fail "expected rider B weatherApiKey='weather-key-b-${SUFFIX}' got: $(printf '%s' "$SB" | jq -r '.weatherApiKey')" $LINENO
check_str_b eiaGasApiKey "eia-key-b-${SUFFIX}" || cv_fail "expected rider B eiaGasApiKey='eia-key-b-${SUFFIX}' got: $(printf '%s' "$SB" | jq -r '.eiaGasApiKey')" $LINENO

# Cleanup
cv_step Cleanup "clear saved settings for both riders" $LINENO
cv_http PUT /api/users/me/settings '{"averageCarMpg":null,"yearlyGoalMiles":null,"oilChangePrice":null,"mileageRateCents":null,"locationLabel":null,"latitude":null,"longitude":null,"weatherApiKey":null,"eiaGasApiKey":null,"gasGrade":"Regular"}' "${AUTH_A[@]}" || true
cv_http PUT /api/users/me/settings '{"averageCarMpg":null,"yearlyGoalMiles":null,"oilChangePrice":null,"mileageRateCents":null,"locationLabel":null,"latitude":null,"longitude":null,"weatherApiKey":null,"eiaGasApiKey":null,"gasGrade":"Regular"}' "${AUTH_B[@]}" || true

echo "CODEVALID_TEST_ASSERTION_OK:api_47116433_4"
