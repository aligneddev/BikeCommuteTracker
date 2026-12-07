#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_47116433_3"
SUFFIX="$(date +%s%N)"
RIDER_NAME="cv-rider-3-${SUFFIX}"
RIDER_PIN="4711"
MILEAGE_RATE="65.5"

# Given
cv_step Given "sign up and identify a new rider with no saved settings" $LINENO
cv_prereq "sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 201
RIDER_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')
[ -n "$RIDER_ID" ] || cv_fail "expected userId in signup response got: $CV_HTTP_BODY" $LINENO

cv_prereq "identify rider with name and PIN" $LINENO
cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 200
[ "$(printf '%s' "$CV_HTTP_BODY" | jq -r '.authorized')" = "true" ] || cv_fail "expected identify authorized=true got: $CV_HTTP_BODY" $LINENO
AUTH=(-H "X-User-Id: ${RIDER_ID}")

# When
cv_step When "rider saves a partial profile with only mileage rate filled in" $LINENO
cv_http PUT /api/users/me/settings "$(jq -nc --argjson r "$MILEAGE_RATE" '{mileageRateCents:$r}')" 200 "${AUTH[@]}"

# Then
cv_step Then "save succeeds, blank fields stay unset, and gas grade has a value" $LINENO
cv_http GET /api/users/me/settings "" 200 "${AUTH[@]}"
[ "$(printf '%s' "$CV_HTTP_BODY" | jq -r '.hasSettings')" = "true" ] || cv_fail "expected hasSettings=true got: $CV_HTTP_BODY" $LINENO

S=$(printf '%s' "$CV_HTTP_BODY" | jq -c '.settings')

check_num() {
  local actual
  actual=$(printf '%s' "$S" | jq -r --arg f "$1" '.[$f]')
  jq -en --argjson a "${actual:-null}" --argjson e "$2" '$a == $e' >/dev/null 2>&1
}

check_null() {
  printf '%s' "$S" | jq -e --arg f "$1" '.[$f] == null' >/dev/null 2>&1
}

check_num mileageRateCents "$MILEAGE_RATE" || cv_fail "expected settings.mileageRateCents=${MILEAGE_RATE} got: $(printf '%s' "$S" | jq -r '.mileageRateCents')" $LINENO

check_null averageCarMpg || cv_fail "expected settings.averageCarMpg to be unset (null) got: $(printf '%s' "$S" | jq -r '.averageCarMpg')" $LINENO
check_null yearlyGoalMiles || cv_fail "expected settings.yearlyGoalMiles to be unset (null) got: $(printf '%s' "$S" | jq -r '.yearlyGoalMiles')" $LINENO
check_null oilChangePrice || cv_fail "expected settings.oilChangePrice to be unset (null) got: $(printf '%s' "$S" | jq -r '.oilChangePrice')" $LINENO
check_null locationLabel || cv_fail "expected settings.locationLabel to be unset (null) got: $(printf '%s' "$S" | jq -r '.locationLabel')" $LINENO
check_null latitude || cv_fail "expected settings.latitude to be unset (null) got: $(printf '%s' "$S" | jq -r '.latitude')" $LINENO
check_null longitude || cv_fail "expected settings.longitude to be unset (null) got: $(printf '%s' "$S" | jq -r '.longitude')" $LINENO
check_null weatherApiKey || cv_fail "expected settings.weatherApiKey to be unset (null) got: $(printf '%s' "$S" | jq -r '.weatherApiKey')" $LINENO
check_null eiaGasApiKey || cv_fail "expected settings.eiaGasApiKey to be unset (null) got: $(printf '%s' "$S" | jq -r '.eiaGasApiKey')" $LINENO

GAS_GRADE=$(printf '%s' "$S" | jq -r '.gasGrade // empty')
[ -n "$GAS_GRADE" ] && [ "$GAS_GRADE" != "null" ] || cv_fail "expected gasGrade to have a value got: '$GAS_GRADE'" $LINENO
[ "$GAS_GRADE" = "Regular" ] || cv_fail "expected default gasGrade to be 'Regular' got '$GAS_GRADE'" $LINENO

# Cleanup
cv_step Cleanup "clear the rider's saved settings" $LINENO
cv_http PUT /api/users/me/settings '{"averageCarMpg":null,"yearlyGoalMiles":null,"oilChangePrice":null,"mileageRateCents":null,"locationLabel":null,"latitude":null,"longitude":null,"weatherApiKey":null,"eiaGasApiKey":null,"gasGrade":"Regular"}' "${AUTH[@]}" || true

echo "CODEVALID_TEST_ASSERTION_OK:api_47116433_3"
