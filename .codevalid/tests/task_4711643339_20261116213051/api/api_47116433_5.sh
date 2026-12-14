#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_47116433_5"
SUFFIX="$(date +%s%N)"
RIDER_NAME="cv-rider-5-${SUFFIX}"
RIDER_PIN="4711"

INITIAL_MPG=28.5
INITIAL_OIL=60.0
INITIAL_RATE=55.0

# Given
cv_step Given "a rider with existing saved settings" $LINENO
cv_prereq "sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 201
RIDER_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')
[ -n "$RIDER_ID" ] || cv_fail "expected userId in signup response got: $CV_HTTP_BODY" $LINENO

cv_prereq "identify rider with name and PIN" $LINENO
cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 200
[ "$(printf '%s' "$CV_HTTP_BODY" | jq -r '.authorized')" = "true" ] || cv_fail "expected identify authorized=true got: $CV_HTTP_BODY" $LINENO
AUTH=(-H "X-User-Id: ${RIDER_ID}")

cv_prereq "save initial valid settings profile" $LINENO
INIT_PAYLOAD=$(jq -nc --argjson mpg "$INITIAL_MPG" --argjson oil "$INITIAL_OIL" --argjson rate "$INITIAL_RATE" '{
  averageCarMpg: $mpg,
  oilChangePrice: $oil,
  mileageRateCents: $rate,
  gasGrade: "Regular"
}')
cv_http PUT /api/users/me/settings "$INIT_PAYLOAD" 200 "${AUTH[@]}"

# When
cv_step When "rider attempts to save non-numeric average car mpg, zero oil change price, and negative mileage rate" $LINENO
INVALID_PAYLOAD='{"averageCarMpg":"not-a-number","oilChangePrice":0,"mileageRateCents":-10}'
cv_http PUT /api/users/me/settings "$INVALID_PAYLOAD" "${AUTH[@]}"

# Then
cv_step Then "saving is blocked with per-field messages and previously saved values remain unchanged" $LINENO
[ "$CV_HTTP_STATUS" = "400" ] || cv_fail "expected HTTP 400 Bad Request, got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO

RESP_LOWER=$(printf '%s' "$CV_HTTP_BODY" | tr '[:upper:]' '[:lower:]')
echo "$RESP_LOWER" | grep -qiE "mpg|average.*car" || cv_fail "expected error response to identify failed average car mpg field, got: $CV_HTTP_BODY" $LINENO
echo "$RESP_LOWER" | grep -qiE "oil.*change|oilchangeprice" || cv_fail "expected error response to identify failed oil change price field, got: $CV_HTTP_BODY" $LINENO
echo "$RESP_LOWER" | grep -qiE "mileage.*rate|mileageratecents" || cv_fail "expected error response to identify failed mileage rate field, got: $CV_HTTP_BODY" $LINENO

cv_prereq "verify previously saved settings remain unchanged" $LINENO
cv_http GET /api/users/me/settings "" 200 "${AUTH[@]}"
S=$(printf '%s' "$CV_HTTP_BODY" | jq -c '.settings')
ACTUAL_MPG=$(printf '%s' "$S" | jq -r '.averageCarMpg')
ACTUAL_OIL=$(printf '%s' "$S" | jq -r '.oilChangePrice')
ACTUAL_RATE=$(printf '%s' "$S" | jq -r '.mileageRateCents')

jq -en --argjson a "$ACTUAL_MPG" --argjson e "$INITIAL_MPG" '$a == $e' >/dev/null 2>&1 || cv_fail "expected averageCarMpg=$INITIAL_MPG, got $ACTUAL_MPG" $LINENO
jq -en --argjson a "$ACTUAL_OIL" --argjson e "$INITIAL_OIL" '$a == $e' >/dev/null 2>&1 || cv_fail "expected oilChangePrice=$INITIAL_OIL, got $ACTUAL_OIL" $LINENO
jq -en --argjson a "$ACTUAL_RATE" --argjson e "$INITIAL_RATE" '$a == $e' >/dev/null 2>&1 || cv_fail "expected mileageRateCents=$INITIAL_RATE, got $ACTUAL_RATE" $LINENO

# Cleanup
cv_step Cleanup "clear saved settings for rider" $LINENO
cv_http PUT /api/users/me/settings '{"averageCarMpg":null,"yearlyGoalMiles":null,"oilChangePrice":null,"mileageRateCents":null,"locationLabel":null,"latitude":null,"longitude":null,"weatherApiKey":null,"eiaGasApiKey":null,"gasGrade":"Regular"}' "${AUTH[@]}" || true

echo "CODEVALID_TEST_ASSERTION_OK:api_47116433_5"
