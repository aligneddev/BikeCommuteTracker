#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="rider-p7-${SUFFIX}"
RIDER_PIN="4826"
USER_ID=""
INITIAL_PRESET_NAME="Baseline Commute-${SUFFIX}"
INITIAL_PRESET_ID=""

EMPTY_NAME="Empty Miles-${SUFFIX}"
ZERO_NAME="Zero Miles-${SUFFIX}"
NEG_NAME="Negative Miles-${SUFFIX}"
TEXT_NAME="Text Miles-${SUFFIX}"

STATUS_EMPTY=""
BODY_EMPTY=""
STATUS_ZERO=""
BODY_ZERO=""
STATUS_NEG=""
BODY_NEG=""
STATUS_TEXT=""
BODY_TEXT=""

# Given
cv_step Given "register rider and create an existing preset" $LINENO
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

cv_prereq "create initial baseline preset" $LINENO
cv_http POST /api/rides/presets "{\"name\":\"${INITIAL_PRESET_NAME}\",\"primaryDirection\":\"SW\",\"periodTag\":\"morning\",\"exactStartTimeLocal\":\"07:30\",\"durationMinutes\":30,\"miles\":10.0}" "${AUTH[@]}"
if [ "$CV_HTTP_STATUS" != "201" ]; then
  cv_fail "expected initial preset create 201 got ${CV_HTTP_STATUS}: ${CV_HTTP_BODY}" $LINENO
fi
INITIAL_PRESET_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.presetId // empty')"
if [ -z "$INITIAL_PRESET_ID" ]; then
  cv_fail "expected presetId in initial preset create response got ${CV_HTTP_BODY}" $LINENO
fi

# When
cv_step When "rider tries to save presets with missing miles, 0, negative number, and non-numeric text" $LINENO
cv_prereq "save preset with miles left empty" $LINENO
cv_http POST /api/rides/presets "{\"name\":\"${EMPTY_NAME}\",\"primaryDirection\":\"SW\",\"periodTag\":\"morning\",\"exactStartTimeLocal\":\"08:00\",\"durationMinutes\":30}" "${AUTH[@]}"
STATUS_EMPTY="$CV_HTTP_STATUS"
BODY_EMPTY="$CV_HTTP_BODY"

cv_prereq "save preset with 0 miles" $LINENO
cv_http POST /api/rides/presets "{\"name\":\"${ZERO_NAME}\",\"primaryDirection\":\"SW\",\"periodTag\":\"morning\",\"exactStartTimeLocal\":\"08:00\",\"durationMinutes\":30,\"miles\":0}" "${AUTH[@]}"
STATUS_ZERO="$CV_HTTP_STATUS"
BODY_ZERO="$CV_HTTP_BODY"

cv_prereq "save preset with negative miles" $LINENO
cv_http POST /api/rides/presets "{\"name\":\"${NEG_NAME}\",\"primaryDirection\":\"SW\",\"periodTag\":\"morning\",\"exactStartTimeLocal\":\"08:00\",\"durationMinutes\":30,\"miles\":-5}" "${AUTH[@]}"
STATUS_NEG="$CV_HTTP_STATUS"
BODY_NEG="$CV_HTTP_BODY"

cv_prereq "save preset with non-numeric text miles" $LINENO
cv_http POST /api/rides/presets "{\"name\":\"${TEXT_NAME}\",\"primaryDirection\":\"SW\",\"periodTag\":\"morning\",\"exactStartTimeLocal\":\"08:00\",\"durationMinutes\":30,\"miles\":\"invalid\"}" "${AUTH[@]}"
STATUS_TEXT="$CV_HTTP_STATUS"
BODY_TEXT="$CV_HTTP_BODY"

# Then
cv_step Then "saves are blocked, rider is asked for positive miles, and presets are unchanged" $LINENO
if [ "$STATUS_EMPTY" != "400" ]; then
  cv_fail "expected empty miles 400 got ${STATUS_EMPTY}: ${BODY_EMPTY}" $LINENO
fi
if ! printf '%s' "$BODY_EMPTY" | grep -qi "greater than 0"; then
  cv_fail "expected empty miles error to ask for positive number (greater than 0), got: ${BODY_EMPTY}" $LINENO
fi

if [ "$STATUS_ZERO" != "400" ]; then
  cv_fail "expected zero miles 400 got ${STATUS_ZERO}: ${BODY_ZERO}" $LINENO
fi
if ! printf '%s' "$BODY_ZERO" | grep -qi "greater than 0"; then
  cv_fail "expected zero miles error to ask for positive number (greater than 0), got: ${BODY_ZERO}" $LINENO
fi

if [ "$STATUS_NEG" != "400" ]; then
  cv_fail "expected negative miles 400 got ${STATUS_NEG}: ${BODY_NEG}" $LINENO
fi
if ! printf '%s' "$BODY_NEG" | grep -qi "greater than 0"; then
  cv_fail "expected negative miles error to ask for positive number (greater than 0), got: ${BODY_NEG}" $LINENO
fi

if [ "$STATUS_TEXT" != "400" ]; then
  cv_fail "expected non-numeric miles 400 got ${STATUS_TEXT}: ${BODY_TEXT}" $LINENO
fi

cv_http GET /api/rides/presets 200 "${AUTH[@]}"
COUNT="$(printf '%s' "$CV_HTTP_BODY" | jq '.presets | length')"
if [ "$COUNT" != "1" ]; then
  cv_fail "expected exactly 1 preset (no preset stored), got ${COUNT} in ${CV_HTTP_BODY}" $LINENO
fi

ACTUAL_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.presets[0].presetId')"
if [ "$ACTUAL_ID" != "$INITIAL_PRESET_ID" ]; then
  cv_fail "expected preset ID ${INITIAL_PRESET_ID} got ${ACTUAL_ID}" $LINENO
fi

ACTUAL_NAME="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.presets[0].name')"
if [ "$ACTUAL_NAME" != "$INITIAL_PRESET_NAME" ]; then
  cv_fail "expected preset name ${INITIAL_PRESET_NAME} got ${ACTUAL_NAME}" $LINENO
fi

ACTUAL_MILES="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.presets[0].miles')"
MILES_MATCH="$(printf '%s' "$CV_HTTP_BODY" | jq '.presets[0].miles == 10.0')"
if [ "$MILES_MATCH" != "true" ]; then
  cv_fail "expected preset miles 10.0 (unchanged), got ${ACTUAL_MILES}" $LINENO
fi

# Cleanup
cv_step Cleanup "delete initial baseline preset" $LINENO
if [ -n "$INITIAL_PRESET_ID" ]; then
  cv_http DELETE "/api/rides/presets/${INITIAL_PRESET_ID}" "${AUTH[@]}" || true
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_33047583_7"
