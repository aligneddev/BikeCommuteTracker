#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="rider-p6-${SUFFIX}"
RIDER_PIN="4826"
PRESET_NAME="Evening Commute-${SUFFIX}"
USER_ID=""
POST_STATUS=""
POST_BODY=""

# Given
cv_step Given "register and identify a rider" $LINENO
cv_prereq "sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}"
if [ "$CV_HTTP_STATUS" != "201" ]; then
  cv_fail "expected signup 201 got ${CV_HTTP_STATUS}" $LINENO
fi

cv_prereq "identify rider" $LINENO
cv_http POST /api/users/identify "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}"
if [ "$CV_HTTP_STATUS" != "200" ]; then
  cv_fail "expected identify 200 got ${CV_HTTP_STATUS}" $LINENO
fi

USER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')"
if [ -z "$USER_ID" ]; then
  cv_fail "expected userId in identify response got ${CV_HTTP_BODY}" $LINENO
fi
AUTH=(-H "X-User-Id: ${USER_ID}")

# When
cv_step When "rider tries to save a preset with period tag other than morning or afternoon" $LINENO
cv_http POST /api/rides/presets "{\"name\":\"${PRESET_NAME}\",\"primaryDirection\":\"SW\",\"periodTag\":\"evening\",\"exactStartTimeLocal\":\"18:00\",\"durationMinutes\":30,\"miles\":10.0}" "${AUTH[@]}"
POST_STATUS="$CV_HTTP_STATUS"
POST_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "verify save was rejected with 400 and preset was not saved" $LINENO
if [ "$POST_STATUS" != "400" ]; then
  cv_fail "expected POST 400 got ${POST_STATUS}: ${POST_BODY}" $LINENO
fi

ERR_CODE="$(printf '%s' "$POST_BODY" | jq -r '.code // empty')"
if [ "$ERR_CODE" != "VALIDATION_FAILED" ]; then
  cv_fail "expected code VALIDATION_FAILED got '${ERR_CODE}' in ${POST_BODY}" $LINENO
fi

ERR_MSG="$(printf '%s' "$POST_BODY" | jq -r '.message // empty')"
if ! printf '%s' "$ERR_MSG" | grep -qi "morning.*afternoon"; then
  cv_fail "expected message to mention morning or afternoon got '${ERR_MSG}'" $LINENO
fi

cv_http GET /api/rides/presets 200 "${AUTH[@]}"
MATCHING="$(printf '%s' "$CV_HTTP_BODY" | jq -c --arg name "$PRESET_NAME" '[.presets[] | select(.name == $name)] | length')"
if [ "$MATCHING" != "0" ]; then
  cv_fail "expected preset '${PRESET_NAME}' not to be saved, but found ${MATCHING} matches in ${CV_HTTP_BODY}" $LINENO
fi

# Cleanup
cv_step Cleanup "no presets were saved" $LINENO

echo "CODEVALID_TEST_ASSERTION_OK:api_33047583_6"
