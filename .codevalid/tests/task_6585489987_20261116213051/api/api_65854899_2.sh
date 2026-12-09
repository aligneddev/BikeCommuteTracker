#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
WIREMOCK_ADMIN_URL="${WIREMOCK_ADMIN_URL:-http://wiremock:8080}"
CASE_ID="api_65854899_2"
SUFFIX="$(date +%s%N)"

# Unique fixed location per run so the hourly lookup record (hour + rounded lat/lon) is new.
LAT_FRAC=$(( (SUFFIX / 1000) % 9000 + 1000 ))          # 1000..9999
LAT="3${LAT_FRAC:0:1}.${LAT_FRAC:1:2}"                  # e.g. 34.56
LON="-8${LAT_FRAC:3:1}.37"
LAT_RE="${LAT//./\\\\.}"
LON_RE="${LON//./\\\\.}"

# Historical ride time (> 92 days before today) -> app calls Open-Meteo /v1/archive.
RIDE_DATE="$(date -u -d '-200 days' +%Y-%m-%d)"
ORIG_RIDE_LOCAL="${RIDE_DATE}T08:20:00"
EDIT_RIDE_LOCAL="${RIDE_DATE}T14:45:00"
STUB_ID=""
USER_ID=""
RIDE_ID=""

# Given
cv_step Given "Rider exists with configured location, Open-Meteo is stubbed for date ${RIDE_DATE}, and an existing ride is saved at ${ORIG_RIDE_LOCAL}" $LINENO
cv_prereq "Register Open-Meteo archive stub in WireMock for lat=${LAT} lon=${LON} date=${RIDE_DATE}" $LINENO
STUB_JSON=$(cat <<JSON
{
  "priority": 1,
  "request": {
    "method": "GET",
    "urlPath": "/v1/archive",
    "queryParameters": {
      "latitude": { "matches": "${LAT_RE}0*" },
      "longitude": { "matches": "${LON_RE}0*" },
      "start_date": { "equalTo": "${RIDE_DATE}" },
      "end_date": { "equalTo": "${RIDE_DATE}" }
    }
  },
  "response": {
    "status": 200,
    "headers": { "Content-Type": "application/json" },
    "jsonBody": {
      "hourly": {
        "time": ["${RIDE_DATE}T08:00", "${RIDE_DATE}T14:00"],
        "temperature_2m": [52.5, 76.0],
        "wind_speed_10m": [7.5, 13.0],
        "wind_direction_10m": [180, 270],
        "relative_humidity_2m": [80, 42],
        "cloud_cover": [60, 15],
        "precipitation": [0.0, 0.25],
        "snowfall": [0.0, 0.0],
        "weather_code": [0, 61]
      }
    }
  }
}
JSON
)
cv_http POST "${WIREMOCK_ADMIN_URL}/__admin/mappings" "$STUB_JSON" 201
STUB_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.id')"
[ -n "$STUB_ID" ] && [ "$STUB_ID" != "null" ] || cv_fail "expected WireMock stub id got '${STUB_ID}'" $LINENO

cv_prereq "Sign up rider" $LINENO
cv_http POST /api/users/signup "{\"name\":\"wx-edit-${SUFFIX}\",\"pin\":\"4321\"}" 201
USER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')"
[ -n "$USER_ID" ] && [ "$USER_ID" != "null" ] || cv_fail "expected userId from signup got '${USER_ID}'" $LINENO
AUTH=(-H "X-User-Id: ${USER_ID}")

cv_prereq "Configure rider fixed location lat=${LAT} lon=${LON}" $LINENO
cv_http PUT /api/users/me/settings "{\"locationLabel\":\"Test Spot ${SUFFIX}\",\"latitude\":${LAT},\"longitude\":${LON},\"averageCarMpg\":30,\"yearlyGoalMiles\":1000,\"oilChangePrice\":50,\"mileageRateCents\":67}" 200 "${AUTH[@]}"

cv_prereq "Create initial ride at ${ORIG_RIDE_LOCAL}" $LINENO
cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${ORIG_RIDE_LOCAL}\",\"miles\":6.0,\"rideMinutes\":25,\"note\":\"original ride ${SUFFIX}\"}" 201 "${AUTH[@]}"
RIDE_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId')"
[ -n "$RIDE_ID" ] && [ "$RIDE_ID" != "null" ] || cv_fail "expected rideId from POST /api/rides got '${RIDE_ID}'" $LINENO

cv_prereq "Verify initial ride carries weather for 08:00 (52.5°F)" $LINENO
cv_http GET /api/rides/history 200 "${AUTH[@]}"
ORIG_ROW="$(printf '%s' "$CV_HTTP_BODY" | jq -c --arg id "$RIDE_ID" '.rides[] | select((.rideId|tostring) == $id)')"
[ -n "$ORIG_ROW" ] || cv_fail "expected ride ${RIDE_ID} in history" $LINENO
printf '%s' "$ORIG_ROW" | jq -e '.temperature == 52.5' >/dev/null || cv_fail "expected initial temperature 52.5 got $(printf '%s' "$ORIG_ROW" | jq -r '.temperature')" $LINENO

cv_prereq "Reset WireMock request journal before action under test" $LINENO
cv_http DELETE "${WIREMOCK_ADMIN_URL}/__admin/requests" 200

# When
cv_step When "Rider requests weather on the edit form for changed ride time ${EDIT_RIDE_LOCAL}" $LINENO
cv_http GET "/api/rides/weather?rideDateTimeLocal=${EDIT_RIDE_LOCAL}" 200 "${AUTH[@]}"
WX="$CV_HTTP_BODY"

# Then
cv_step Then "Response carries provider weather values for the edited ride time and existing ride is unchanged" $LINENO
[ "$(printf '%s' "$WX" | jq -r '.isAvailable')" = "true" ] || cv_fail "expected isAvailable=true got $(printf '%s' "$WX" | jq -c .)" $LINENO
printf '%s' "$WX" | jq -e '.temperature == 76' >/dev/null || cv_fail "expected temperature 76 got $(printf '%s' "$WX" | jq -r '.temperature')" $LINENO
printf '%s' "$WX" | jq -e '.windSpeedMph == 13' >/dev/null || cv_fail "expected windSpeedMph 13 got $(printf '%s' "$WX" | jq -r '.windSpeedMph')" $LINENO
printf '%s' "$WX" | jq -e '.windDirectionDeg == 270' >/dev/null || cv_fail "expected windDirectionDeg 270 got $(printf '%s' "$WX" | jq -r '.windDirectionDeg')" $LINENO
printf '%s' "$WX" | jq -e '.relativeHumidityPercent == 42' >/dev/null || cv_fail "expected relativeHumidityPercent 42 got $(printf '%s' "$WX" | jq -r '.relativeHumidityPercent')" $LINENO
printf '%s' "$WX" | jq -e '.cloudCoverPercent == 15' >/dev/null || cv_fail "expected cloudCoverPercent 15 got $(printf '%s' "$WX" | jq -r '.cloudCoverPercent')" $LINENO
printf '%s' "$WX" | jq -e '.precipitationType == "rain"' >/dev/null || cv_fail "expected precipitationType rain got $(printf '%s' "$WX" | jq -r '.precipitationType')" $LINENO

cv_prereq "Check provider was called server-side with the rider's configured location for the new hour" $LINENO
cv_http GET "${WIREMOCK_ADMIN_URL}/__admin/requests" 200
CALLS="$(printf '%s' "$CV_HTTP_BODY" | jq --arg lat "$LAT" --arg lon "$LON" \
  '[.requests[] | select(.request.url | startswith("/v1/archive")) | select(.request.queryParams.latitude.values[0] | startswith($lat)) | select(.request.queryParams.longitude.values[0] | startswith($lon))] | length')"
[ "$CALLS" -ge 1 ] || cv_fail "expected >=1 Open-Meteo archive call for lat=${LAT} lon=${LON} got ${CALLS}" $LINENO

cv_prereq "Verify the existing ride remains unchanged in history before save" $LINENO
cv_http GET /api/rides/history 200 "${AUTH[@]}"
CURRENT_ROW="$(printf '%s' "$CV_HTTP_BODY" | jq -c --arg id "$RIDE_ID" '.rides[] | select((.rideId|tostring) == $id)')"
[ -n "$CURRENT_ROW" ] || cv_fail "expected ride ${RIDE_ID} in history" $LINENO
printf '%s' "$CURRENT_ROW" | jq -e '.temperature == 52.5' >/dev/null || cv_fail "expected stored ride temperature still 52.5 got $(printf '%s' "$CURRENT_ROW" | jq -r '.temperature')" $LINENO
printf '%s' "$CURRENT_ROW" | jq -e --arg orig "${ORIG_RIDE_LOCAL}" '.rideDateTimeLocal | startswith($orig)' >/dev/null || cv_fail "expected stored ride time still ${ORIG_RIDE_LOCAL} got $(printf '%s' "$CURRENT_ROW" | jq -r '.rideDateTimeLocal')" $LINENO

# Cleanup
cv_step Cleanup "Delete the ride, remove WireMock stub and clear rider location" $LINENO
[ -z "$RIDE_ID" ] || cv_http DELETE "/api/rides/${RIDE_ID}" "${AUTH[@]}"
[ -z "$STUB_ID" ] || cv_http DELETE "${WIREMOCK_ADMIN_URL}/__admin/mappings/${STUB_ID}"
[ -z "$USER_ID" ] || cv_http PUT /api/users/me/settings '{"locationLabel":null,"latitude":null,"longitude":null}' "${AUTH[@]}"

echo "CODEVALID_TEST_ASSERTION_OK:api_65854899_2"
