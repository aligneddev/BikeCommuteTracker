#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
WIREMOCK_ADMIN_URL="${WIREMOCK_ADMIN_URL:-http://wiremock:8080}"
CASE_ID="api_65854899_3"
SUFFIX="$(date +%s%N)"

# Unique fixed location per run so the hourly lookup record (hour + rounded lat/lon) is new.
LAT_FRAC=$(( (SUFFIX / 1000) % 9000 + 1000 ))          # 1000..9999
LAT="3${LAT_FRAC:0:1}.${LAT_FRAC:1:2}"                  # e.g. 34.56
LON="-8${LAT_FRAC:3:1}.37"
LAT_RE="${LAT//./\\\\.}"
LON_RE="${LON//./\\\\.}"

# Historical ride time (> 92 days before today) -> app calls Open-Meteo /v1/archive.
RIDE_DATE="$(date -u -d '-200 days' +%Y-%m-%d)"
RIDE_LOCAL="${RIDE_DATE}T14:30:00"
STUB_ID=""
USER_ID=""
RIDE_ID=""

# Given
cv_step Given "Rider with configured fixed location exists and Open-Meteo archive has no record for ride time ${RIDE_LOCAL}" $LINENO
cv_prereq "Register Open-Meteo archive stub in WireMock for lat=${LAT} lon=${LON} date=${RIDE_DATE} with data only for other hours" $LINENO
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
        "time": ["${RIDE_DATE}T06:00", "${RIDE_DATE}T07:00"],
        "temperature_2m": [45.0, 48.0],
        "wind_speed_10m": [5.0, 6.0],
        "wind_direction_10m": [90, 100],
        "relative_humidity_2m": [60, 65],
        "cloud_cover": [10, 20],
        "precipitation": [0.0, 0.0],
        "snowfall": [0.0, 0.0],
        "weather_code": [0, 0]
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
cv_http POST /api/users/signup "{\"name\":\"wx-nodata-${SUFFIX}\",\"pin\":\"4321\"}" 201
USER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')"
[ -n "$USER_ID" ] && [ "$USER_ID" != "null" ] || cv_fail "expected userId from signup got '${USER_ID}'" $LINENO
AUTH=(-H "X-User-Id: ${USER_ID}")

cv_prereq "Configure rider fixed location lat=${LAT} lon=${LON}" $LINENO
cv_http PUT /api/users/me/settings "{\"locationLabel\":\"NoData Spot ${SUFFIX}\",\"latitude\":${LAT},\"longitude\":${LON},\"averageCarMpg\":30,\"yearlyGoalMiles\":1000,\"oilChangePrice\":50,\"mileageRateCents\":67}" 200 "${AUTH[@]}"

cv_prereq "Reset WireMock request journal" $LINENO
cv_http DELETE "${WIREMOCK_ADMIN_URL}/__admin/requests" 200

# When
cv_step When "Rider requests weather on the ride form for a time the provider has no data for and saves the ride" $LINENO
cv_http GET "/api/rides/weather?rideDateTimeLocal=${RIDE_LOCAL}" 200 "${AUTH[@]}"
WX="$CV_HTTP_BODY"

cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${RIDE_LOCAL}\",\"miles\":6.5,\"rideMinutes\":28,\"note\":\"weather no data ${SUFFIX}\"}" 201 "${AUTH[@]}"
RIDE_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId')"
[ -n "$RIDE_ID" ] && [ "$RIDE_ID" != "null" ] || cv_fail "expected rideId from POST /api/rides got '${RIDE_ID}'" $LINENO

# Then
cv_step Then "Preview response reports weather unavailable with empty fields and saved ride has no fabricated weather values" $LINENO
[ "$(printf '%s' "$WX" | jq -r '.isAvailable')" = "false" ] || cv_fail "expected isAvailable=false got $(printf '%s' "$WX" | jq -c .)" $LINENO
printf '%s' "$WX" | jq -e '.temperature == null' >/dev/null || cv_fail "expected temperature null got $(printf '%s' "$WX" | jq -r '.temperature')" $LINENO
printf '%s' "$WX" | jq -e '.windSpeedMph == null' >/dev/null || cv_fail "expected windSpeedMph null got $(printf '%s' "$WX" | jq -r '.windSpeedMph')" $LINENO
printf '%s' "$WX" | jq -e '.windDirectionDeg == null' >/dev/null || cv_fail "expected windDirectionDeg null got $(printf '%s' "$WX" | jq -r '.windDirectionDeg')" $LINENO
printf '%s' "$WX" | jq -e '.relativeHumidityPercent == null' >/dev/null || cv_fail "expected relativeHumidityPercent null got $(printf '%s' "$WX" | jq -r '.relativeHumidityPercent')" $LINENO
printf '%s' "$WX" | jq -e '.cloudCoverPercent == null' >/dev/null || cv_fail "expected cloudCoverPercent null got $(printf '%s' "$WX" | jq -r '.cloudCoverPercent')" $LINENO
printf '%s' "$WX" | jq -e '.precipitationType == null' >/dev/null || cv_fail "expected precipitationType null got $(printf '%s' "$WX" | jq -r '.precipitationType')" $LINENO

cv_prereq "Verify ride was saved and persisted without fabricated weather values" $LINENO
cv_http GET /api/rides/history 200 "${AUTH[@]}"
ROW="$(printf '%s' "$CV_HTTP_BODY" | jq -c --arg id "$RIDE_ID" '.rides[] | select((.rideId|tostring) == $id)')"
[ -n "$ROW" ] || cv_fail "expected ride ${RIDE_ID} in history got none" $LINENO
printf '%s' "$ROW" | jq -e '.temperature == null' >/dev/null || cv_fail "expected stored temperature null got $(printf '%s' "$ROW" | jq -r '.temperature')" $LINENO
printf '%s' "$ROW" | jq -e '.windSpeedMph == null' >/dev/null || cv_fail "expected stored windSpeedMph null got $(printf '%s' "$ROW" | jq -r '.windSpeedMph')" $LINENO
printf '%s' "$ROW" | jq -e '.windDirectionDeg == null' >/dev/null || cv_fail "expected stored windDirectionDeg null got $(printf '%s' "$ROW" | jq -r '.windDirectionDeg')" $LINENO
printf '%s' "$ROW" | jq -e '.relativeHumidityPercent == null' >/dev/null || cv_fail "expected stored relativeHumidityPercent null got $(printf '%s' "$ROW" | jq -r '.relativeHumidityPercent')" $LINENO
printf '%s' "$ROW" | jq -e '.cloudCoverPercent == null' >/dev/null || cv_fail "expected stored cloudCoverPercent null got $(printf '%s' "$ROW" | jq -r '.cloudCoverPercent')" $LINENO
printf '%s' "$ROW" | jq -e '.precipitationType == null' >/dev/null || cv_fail "expected stored precipitationType null got $(printf '%s' "$ROW" | jq -r '.precipitationType')" $LINENO

cv_prereq "Check provider was called server-side with rider configured location" $LINENO
cv_http GET "${WIREMOCK_ADMIN_URL}/__admin/requests" 200
CALLS="$(printf '%s' "$CV_HTTP_BODY" | jq --arg lat "$LAT" --arg lon "$LON" \
  '[.requests[] | select(.request.url | startswith("/v1/archive")) | select(.request.queryParams.latitude.values[0] | startswith($lat)) | select(.request.queryParams.longitude.values[0] | startswith($lon))] | length')"
[ "$CALLS" -ge 1 ] || cv_fail "expected >=1 Open-Meteo archive call for lat=${LAT} lon=${LON} got ${CALLS}" $LINENO

# Cleanup
cv_step Cleanup "Delete the ride, remove WireMock stub and clear rider location" $LINENO
[ -z "$RIDE_ID" ] || cv_http DELETE "/api/rides/${RIDE_ID}" "${AUTH[@]}"
[ -z "$STUB_ID" ] || cv_http DELETE "${WIREMOCK_ADMIN_URL}/__admin/mappings/${STUB_ID}"
[ -z "$USER_ID" ] || cv_http PUT /api/users/me/settings '{"locationLabel":null,"latitude":null,"longitude":null}' "${AUTH[@]}"

echo "CODEVALID_TEST_ASSERTION_OK:api_65854899_3"
