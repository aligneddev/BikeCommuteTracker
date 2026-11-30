#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="preset-rider-${SUFFIX}"
RIDER_PIN="4826"
USER_ID=""
PRESET_1_ID=""
PRESET_2_ID=""
PUT_STATUS=""
PUT_BODY=""
DEL_STATUS=""
DEL_BODY=""

# Given
cv_step Given "Rider registers and creates two ride presets" $LINENO
cv_prereq "Sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}"
if [ "$CV_HTTP_STATUS" != "201" ]; then
  cv_fail "expected signup 201 got ${CV_HTTP_STATUS}" $LINENO
fi

cv_prereq "Identify rider" $LINENO
cv_http POST /api/users/identify "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}"
if [ "$CV_HTTP_STATUS" != "200" ]; then
  cv_fail "expected identify 200 got ${CV_HTTP_STATUS}" $LINENO
fi

USER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')"
if [ -z "$USER_ID" ]; then
  cv_fail "expected userId in identify response got ${CV_HTTP_BODY}" $LINENO
fi
AUTH=(-H "X-User-Id: ${USER_ID}")

cv_prereq "Create preset 1 (Morning Commute, SW, morning, 07:00, 30 min, 10.0 mi)" $LINENO
cv_http POST /api/rides/presets '{"name":"Morning Commute","primaryDirection":"SW","periodTag":"morning","exactStartTimeLocal":"07:00","durationMinutes":30,"miles":10.0}' "${AUTH[@]}"
if [ "$CV_HTTP_STATUS" != "201" ]; then
  cv_fail "expected create preset 1 201 got ${CV_HTTP_STATUS}: ${CV_HTTP_BODY}" $LINENO
fi
PRESET_1_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.presetId // empty')"
if [ -z "$PRESET_1_ID" ]; then
  cv_fail "expected presetId for preset 1 got ${CV_HTTP_BODY}" $LINENO
fi

cv_prereq "Create preset 2 (Evening Commute, NE, afternoon, 17:30, 45 min, 12.5 mi)" $LINENO
cv_http POST /api/rides/presets '{"name":"Evening Commute","primaryDirection":"NE","periodTag":"afternoon","exactStartTimeLocal":"17:30","durationMinutes":45,"miles":12.5}' "${AUTH[@]}"
if [ "$CV_HTTP_STATUS" != "201" ]; then
  cv_fail "expected create preset 2 201 got ${CV_HTTP_STATUS}: ${CV_HTTP_BODY}" $LINENO
fi
PRESET_2_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.presetId // empty')"
if [ -z "$PRESET_2_ID" ]; then
  cv_fail "expected presetId for preset 2 got ${CV_HTTP_BODY}" $LINENO
fi

# When
cv_step When "Rider updates miles and start time of preset 1 and removes preset 2" $LINENO
cv_prereq "Update preset 1 with start time 07:45 and miles 15.0" $LINENO
cv_http PUT "/api/rides/presets/${PRESET_1_ID}" '{"name":"Morning Commute","primaryDirection":"SW","periodTag":"morning","exactStartTimeLocal":"07:45","durationMinutes":30,"miles":15.0}' "${AUTH[@]}"
PUT_STATUS="$CV_HTTP_STATUS"
PUT_BODY="$CV_HTTP_BODY"

cv_prereq "Remove preset 2" $LINENO
cv_http DELETE "/api/rides/presets/${PRESET_2_ID}" "${AUTH[@]}"
DEL_STATUS="$CV_HTTP_STATUS"
DEL_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "Updated preset returns new values and removed preset is absent from list" $LINENO
if [ "$PUT_STATUS" != "200" ]; then
  cv_fail "expected PUT 200 got ${PUT_STATUS}: ${PUT_BODY}" $LINENO
fi

ACTUAL_TIME="$(printf '%s' "$PUT_BODY" | jq -r '.exactStartTimeLocal // empty')"
if [ "$ACTUAL_TIME" != "07:45" ]; then
  cv_fail "expected updated exactStartTimeLocal=07:45 in PUT response got ${ACTUAL_TIME}" $LINENO
fi

MILES_MATCH="$(printf '%s' "$PUT_BODY" | jq '.miles == 15.0')"
if [ "$MILES_MATCH" != "true" ]; then
  cv_fail "expected updated miles=15.0 in PUT response got $(printf '%s' "$PUT_BODY" | jq -r '.miles')" $LINENO
fi

if [ "$DEL_STATUS" != "200" ]; then
  cv_fail "expected DELETE 200 got ${DEL_STATUS}: ${DEL_BODY}" $LINENO
fi

cv_http GET /api/rides/presets 200 "${AUTH[@]}"

P1="$(printf '%s' "$CV_HTTP_BODY" | jq -c --argjson id "$PRESET_1_ID" '[.presets[] | select(.presetId == $id)] | first // empty')"
if [ -z "$P1" ]; then
  cv_fail "expected preset 1 (${PRESET_1_ID}) in presets list got ${CV_HTTP_BODY}" $LINENO
fi

P1_TIME="$(printf '%s' "$P1" | jq -r '.exactStartTimeLocal')"
if [ "$P1_TIME" != "07:45" ]; then
  cv_fail "expected preset 1 exactStartTimeLocal=07:45 in list got ${P1_TIME}" $LINENO
fi

P1_MILES_MATCH="$(printf '%s' "$P1" | jq '.miles == 15.0')"
if [ "$P1_MILES_MATCH" != "true" ]; then
  cv_fail "expected preset 1 miles=15.0 in list got $(printf '%s' "$P1" | jq -r '.miles')" $LINENO
fi

P2="$(printf '%s' "$CV_HTTP_BODY" | jq -c --argjson id "$PRESET_2_ID" '[.presets[] | select(.presetId == $id)] | first // empty')"
if [ -n "$P2" ]; then
  cv_fail "expected removed preset 2 (${PRESET_2_ID}) to be absent from presets list but found ${P2}" $LINENO
fi

# Cleanup
cv_step Cleanup "Delete remaining presets" $LINENO
if [ -n "$PRESET_1_ID" ]; then
  cv_http DELETE "/api/rides/presets/${PRESET_1_ID}" "${AUTH[@]}" || true
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_33047583_3"
