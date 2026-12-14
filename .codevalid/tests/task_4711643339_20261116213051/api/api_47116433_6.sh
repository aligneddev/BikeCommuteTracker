#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_47116433_6"
SUFFIX="$(date +%s%N)"
RIDER_NAME="cv-rider-6-${SUFFIX}"
RIDER_PIN="4711"

# Given
cv_step Given "a rider with a saved gas grade of Premium" $LINENO
cv_prereq "sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 201
RIDER_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')
[ -n "$RIDER_ID" ] || cv_fail "expected userId in signup response got: $CV_HTTP_BODY" $LINENO

cv_prereq "identify rider with name and PIN" $LINENO
cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 200
[ "$(printf '%s' "$CV_HTTP_BODY" | jq -r '.authorized')" = "true" ] || cv_fail "expected identify authorized=true got: $CV_HTTP_BODY" $LINENO
AUTH=(-H "X-User-Id: ${RIDER_ID}")

cv_prereq "save initial gas grade as Premium" $LINENO
cv_http PUT /api/users/me/settings '{"gasGrade":"Premium"}' 200 "${AUTH[@]}"

cv_prereq "verify initial gas grade is Premium" $LINENO
cv_http GET /api/users/me/settings "" 200 "${AUTH[@]}"
[ "$(printf '%s' "$CV_HTTP_BODY" | jq -r '.settings.gasGrade')" = "Premium" ] || cv_fail "expected initial gasGrade=Premium got: $(printf '%s' "$CV_HTTP_BODY" | jq -r '.settings.gasGrade')" $LINENO

# When
cv_step When "rider tries to save a gas grade other than Regular or Premium and tries to clear it" $LINENO
cv_http PUT /api/users/me/settings '{"gasGrade":"Diesel"}' "${AUTH[@]}"
cv_http PUT /api/users/me/settings '{"gasGrade":null}' "${AUTH[@]}"

# Then
cv_step Then "the save does not store an invalid or empty grade and the previously saved grade remains" $LINENO
cv_http GET /api/users/me/settings "" 200 "${AUTH[@]}"
CURRENT_GRADE=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.settings.gasGrade // empty')
[ "$CURRENT_GRADE" = "Premium" ] || cv_fail "expected previously saved gas grade 'Premium' to remain, got '$CURRENT_GRADE'" $LINENO

# Cleanup
cv_step Cleanup "clear saved settings for rider" $LINENO
cv_http PUT /api/users/me/settings '{"averageCarMpg":null,"yearlyGoalMiles":null,"oilChangePrice":null,"mileageRateCents":null,"locationLabel":null,"latitude":null,"longitude":null,"weatherApiKey":null,"eiaGasApiKey":null,"gasGrade":"Regular"}' "${AUTH[@]}" || true

echo "CODEVALID_TEST_ASSERTION_OK:api_47116433_6"
