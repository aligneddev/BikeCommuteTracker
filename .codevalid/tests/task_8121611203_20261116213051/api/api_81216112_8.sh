#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
CASE_ID="api_81216112_8"
SUFFIX="$(date +%s%N)"
RIDER_NAME="preset-rider-${SUFFIX}"
RIDER_PIN="1234"
PRESET_ID=""
RIDE_ID=""
AUTH=()

# Given
cv_step Given "a rider with a saved preset having direction NE, start 07:15, 40 min, 9.2 miles" $LINENO

cv_prereq "sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 201
RIDER_ID="$(jq -r '.userId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$RIDER_ID" ] || cv_fail "expected userId in signup response got ${CV_HTTP_BODY}" $LINENO
AUTH=(-H "X-User-Id: ${RIDER_ID}")

cv_prereq "create ride preset with direction NE, start 07:15, 40 min, 9.2 miles" $LINENO
PRESET_BODY="$(jq -nc \
  --arg name "Commute NE ${SUFFIX}" \
  --arg dir "NE" \
  --arg tag "morning" \
  --arg start "07:15" \
  --argjson dur 40 \
  --argjson mi 9.2 \
  '{name:$name,primaryDirection:$dir,periodTag:$tag,exactStartTimeLocal:$start,durationMinutes:$dur,miles:$mi}')"
cv_http POST /api/rides/presets "$PRESET_BODY" 201 "${AUTH[@]}"
PRESET_ID="$(jq -r '.presetId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$PRESET_ID" ] && [ "$PRESET_ID" != "null" ] || cv_fail "expected presetId in create preset response got ${CV_HTTP_BODY}" $LINENO

cv_prereq "verify saved preset is listed with correct values" $LINENO
cv_http GET /api/rides/presets 200 "${AUTH[@]}"
PRESET_ROW="$(jq -c --argjson id "$PRESET_ID" '.presets[] | select(.presetId == $id)' <<<"$CV_HTTP_BODY")"
[ -n "$PRESET_ROW" ] || cv_fail "expected preset ${PRESET_ID} in presets list got ${CV_HTTP_BODY}" $LINENO
[ "$(jq -r '.primaryDirection' <<<"$PRESET_ROW")" = "NE" ] || cv_fail "expected preset primaryDirection NE got $(jq -r '.primaryDirection' <<<"$PRESET_ROW")" $LINENO
[ "$(jq -r '.exactStartTimeLocal' <<<"$PRESET_ROW")" = "07:15" ] || cv_fail "expected preset exactStartTimeLocal 07:15 got $(jq -r '.exactStartTimeLocal' <<<"$PRESET_ROW")" $LINENO
[ "$(jq -r '.durationMinutes' <<<"$PRESET_ROW")" = "40" ] || cv_fail "expected preset durationMinutes 40 got $(jq -r '.durationMinutes' <<<"$PRESET_ROW")" $LINENO
jq -e '.miles == 9.2' <<<"$PRESET_ROW" >/dev/null || cv_fail "expected preset miles 9.2 got $(jq -r '.miles' <<<"$PRESET_ROW")" $LINENO

# When
cv_step When "rider saves a ride filled with the preset values and selectedPresetId" $LINENO
RIDE_DATE="2026-11-16"
RIDE_DT="${RIDE_DATE}T07:15:00"
RECORD_BODY="$(jq -nc \
  --arg dt "$RIDE_DT" \
  --argjson mi 9.2 \
  --argjson dur 40 \
  --arg dir "NE" \
  --argjson pid "$PRESET_ID" \
  '{rideDateTimeLocal:$dt,miles:$mi,rideMinutes:$dur,primaryTravelDirection:$dir,selectedPresetId:$pid}')"
cv_http POST /api/rides "$RECORD_BODY" 201 "${AUTH[@]}"
RIDE_ID="$(jq -r '.rideId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$RIDE_ID" ] && [ "$RIDE_ID" != "0" ] || cv_fail "expected rideId in response got ${CV_HTTP_BODY}" $LINENO

# Then
cv_step Then "saved ride stores direction NE, start 07:15, duration 40, and miles 9.2" $LINENO
cv_http GET "/api/rides/history?page=1&pageSize=25" 200 "${AUTH[@]}"
RIDE_ROW="$(jq -c --argjson id "$RIDE_ID" '.rides[] | select(.rideId == $id)' <<<"$CV_HTTP_BODY")"
[ -n "$RIDE_ROW" ] || cv_fail "expected ride ${RIDE_ID} in ride history got ${CV_HTTP_BODY}" $LINENO

[ "$(jq -r '.primaryTravelDirection' <<<"$RIDE_ROW")" = "NE" ] \
  || cv_fail "expected primaryTravelDirection NE got $(jq -r '.primaryTravelDirection' <<<"$RIDE_ROW")" $LINENO
jq -e '.miles == 9.2' <<<"$RIDE_ROW" >/dev/null \
  || cv_fail "expected miles 9.2 got $(jq -r '.miles' <<<"$RIDE_ROW")" $LINENO
jq -e '.rideMinutes == 40' <<<"$RIDE_ROW" >/dev/null \
  || cv_fail "expected rideMinutes 40 got $(jq -r '.rideMinutes' <<<"$RIDE_ROW")" $LINENO
GOT_DT="$(jq -r '.rideDateTimeLocal' <<<"$RIDE_ROW")"
case "$GOT_DT" in
  *"07:15:00"*) ;;
  *) cv_fail "expected ride start time 07:15:00 got ${GOT_DT}" $LINENO ;;
esac

cv_prereq "verify preset lastUsedAtUtc was updated by the ride save" $LINENO
cv_http GET /api/rides/presets 200 "${AUTH[@]}"
UPDATED_PRESET="$(jq -c --argjson id "$PRESET_ID" '.presets[] | select(.presetId == $id)' <<<"$CV_HTTP_BODY")"
LAST_USED="$(jq -r '.lastUsedAtUtc // empty' <<<"$UPDATED_PRESET")"
[ -n "$LAST_USED" ] && [ "$LAST_USED" != "null" ] || cv_fail "expected lastUsedAtUtc set on preset got ${UPDATED_PRESET}" $LINENO

# Cleanup
cv_step Cleanup "delete the recorded ride and preset" $LINENO
if [ -n "$RIDE_ID" ]; then
  cv_http DELETE "/api/rides/${RIDE_ID}" "${AUTH[@]}" || true
fi
if [ -n "$PRESET_ID" ]; then
  cv_http DELETE "/api/rides/presets/${PRESET_ID}" "${AUTH[@]}" || true
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_81216112_8"
