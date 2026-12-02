#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
WIREMOCK_ADMIN_URL="${WIREMOCK_ADMIN_URL:-http://wiremock:8080}"
CASE_ID="api_65854899_15"
SUFFIX="$(date +%s%N)"

# Unique fixed location per run so no hourly lookup record exists yet for it.
FRAC=$(( (SUFFIX / 1000) % 9000 + 1000 ))
LAT="4${FRAC:0:1}.${FRAC:1:2}"
LON="-9${FRAC:3:1}.41"
LAT_RE="${LAT//./\\\\.}"
LON_RE="${LON//./\\\\.}"

# Historical ride time (> 92 days ago) -> app calls Open-Meteo /v1/archive.
RIDE_DATE="$(date -u -d '-140 days' +%Y-%m-%d)"
RIDE1_TIME="${RIDE_DATE}T09:10:00"
RIDE2_TIME="${RIDE_DATE}T09:20:00"
STUB_ID=""
USER_ID=""
RIDE1_ID=""
RIDE2_ID=""

# Given
cv_step Given "Rider exists with configured location, Open-Meteo is stubbed, and first ride is saved at 09:10 creating the lookup record" $LINENO
cv_prereq "Register Open-Meteo archive stub for lat=${LAT} lon=${LON} date=${RIDE_DATE}" $LINENO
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
        "time": ["${RIDE_DATE}T08:00", "${RIDE_DATE}T09:00", "${RIDE_DATE}T10:00"],
        "temperature_2m": [58.0, 64.5, 71.0],
        "wind_speed_10m": [8.0, 12.25, 15.0],
        "wind_direction_10m": [150, 210, 240],
        "relative_humidity_2m": [65, 54, 45],
        "cloud_cover": [25, 40, 60],
        "precipitation": [0.0, 0.0, 0.0],
        "snowfall": [0.0, 0.0, 0.0],
        "weather_code": [0, 0, 0]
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
cv_http POST /api/users/signup "{\"name\":\"reuse-wx-${SUFFIX}\",\"pin\":\"1234\"}" 201
USER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')"
[ -n "$USER_ID" ] && [ "$USER_ID" != "null" ] || cv_fail "expected userId from signup got '${USER_ID}'" $LINENO
AUTH=(-H "X-User-Id: ${USER_ID}")

cv_prereq "Configure rider fixed location lat=${LAT} lon=${LON}" $LINENO
cv_http PUT /api/users/me/settings "{\"locationLabel\":\"Reuse Spot ${SUFFIX}\",\"latitude\":${LAT},\"longitude\":${LON},\"averageCarMpg\":30,\"yearlyGoalMiles\":1000,\"oilChangePrice\":50,\"mileageRateCents\":67}" 200 "${AUTH[@]}"

cv_prereq "Reset WireMock request journal before initial ride save" $LINENO
cv_http DELETE "${WIREMOCK_ADMIN_URL}/__admin/requests" 200

cv_prereq "Rider saves first ride at 09:10 creating the initial lookup record" $LINENO
cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${RIDE1_TIME}\",\"miles\":5.5,\"rideMinutes\":22,\"note\":\"first ride 09:10 ${SUFFIX}\"}" 201 "${AUTH[@]}"
RIDE1_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId')"
[ -n "$RIDE1_ID" ] && [ "$RIDE1_ID" != "null" ] || cv_fail "expected rideId from first POST /api/rides got '${RIDE1_ID}'" $LINENO

cv_prereq "Verify first ride received weather from provider and provider was called" $LINENO
cv_http GET /api/rides/history 200 "${AUTH[@]}"
RIDE1_ROW="$(printf '%s' "$CV_HTTP_BODY" | jq -c --arg id "$RIDE1_ID" '.rides[] | select((.rideId|tostring) == $id)')"
[ -n "$RIDE1_ROW" ] || cv_fail "expected ride ${RIDE1_ID} in history" $LINENO
printf '%s' "$RIDE1_ROW" | jq -e '.temperature == 64.5' >/dev/null || cv_fail "expected ride 1 temperature 64.5 got $(printf '%s' "$RIDE1_ROW" | jq -r '.temperature')" $LINENO

cv_http GET "${WIREMOCK_ADMIN_URL}/__admin/requests" 200
INITIAL_CALLS="$(printf '%s' "$CV_HTTP_BODY" | jq --arg lat "$LAT" --arg lon "$LON" --arg d "$RIDE_DATE" \
  '[.requests[] | select(.request.url | startswith("/v1/archive")) | select(.request.queryParams.latitude.values[0] | startswith($lat)) | select(.request.queryParams.longitude.values[0] | startswith($lon)) | select(.request.queryParams.start_date.values[0] == $d)] | length')"
[ "$INITIAL_CALLS" -ge 1 ] || cv_fail "expected >=1 initial provider call for lat=${LAT} lon=${LON} date=${RIDE_DATE} got ${INITIAL_CALLS}" $LINENO

cv_prereq "Reset WireMock request journal before action under test" $LINENO
cv_http DELETE "${WIREMOCK_ADMIN_URL}/__admin/requests" 200

# When
cv_step When "Rider saves a second ride at 09:20 at the same location" $LINENO
cv_http POST /api/rides "{\"rideDateTimeLocal\":\"${RIDE2_TIME}\",\"miles\":7.0,\"rideMinutes\":28,\"note\":\"second ride 09:20 ${SUFFIX}\"}" 201 "${AUTH[@]}"
RIDE2_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId')"
[ -n "$RIDE2_ID" ] && [ "$RIDE2_ID" != "null" ] || cv_fail "expected rideId from second POST /api/rides got '${RIDE2_ID}'" $LINENO

# Then
cv_step Then "Second ride reuses existing lookup record without calling provider and receives complete weather fields equal to stored values" $LINENO
cv_prereq "Verify provider was not called for second ride" $LINENO
cv_http GET "${WIREMOCK_ADMIN_URL}/__admin/requests" 200
NEW_CALLS="$(printf '%s' "$CV_HTTP_BODY" | jq --arg lat "$LAT" --arg lon "$LON" --arg d "$RIDE_DATE" \
  '[.requests[] | select(.request.url | startswith("/v1/archive")) | select(.request.queryParams.latitude.values[0] | startswith($lat)) | select(.request.queryParams.longitude.values[0] | startswith($lon)) | select(.request.queryParams.start_date.values[0] == $d)] | length')"
[ "$NEW_CALLS" -eq 0 ] || cv_fail "expected 0 new provider calls for second ride got ${NEW_CALLS}" $LINENO

cv_prereq "Verify second ride received complete weather fields equal to stored values" $LINENO
cv_http GET /api/rides/history 200 "${AUTH[@]}"
RIDE1_ROW="$(printf '%s' "$CV_HTTP_BODY" | jq -c --arg id "$RIDE1_ID" '.rides[] | select((.rideId|tostring) == $id)')"
RIDE2_ROW="$(printf '%s' "$CV_HTTP_BODY" | jq -c --arg id "$RIDE2_ID" '.rides[] | select((.rideId|tostring) == $id)')"
[ -n "$RIDE2_ROW" ] || cv_fail "expected ride ${RIDE2_ID} in history" $LINENO

printf '%s' "$RIDE2_ROW" | jq -e '.temperature == 64.5' >/dev/null || cv_fail "expected second ride temperature 64.5 got $(printf '%s' "$RIDE2_ROW" | jq -r '.temperature')" $LINENO
printf '%s' "$RIDE2_ROW" | jq -e '.windSpeedMph == 12.25' >/dev/null || cv_fail "expected second ride windSpeedMph 12.25 got $(printf '%s' "$RIDE2_ROW" | jq -r '.windSpeedMph')" $LINENO
printf '%s' "$RIDE2_ROW" | jq -e '.windDirectionDeg == 210' >/dev/null || cv_fail "expected second ride windDirectionDeg 210 got $(printf '%s' "$RIDE2_ROW" | jq -r '.windDirectionDeg')" $LINENO
printf '%s' "$RIDE2_ROW" | jq -e '.relativeHumidityPercent == 54' >/dev/null || cv_fail "expected second ride relativeHumidityPercent 54 got $(printf '%s' "$RIDE2_ROW" | jq -r '.relativeHumidityPercent')" $LINENO
printf '%s' "$RIDE2_ROW" | jq -e '.cloudCoverPercent == 40' >/dev/null || cv_fail "expected second ride cloudCoverPercent 40 got $(printf '%s' "$RIDE2_ROW" | jq -r '.cloudCoverPercent')" $LINENO
printf '%s' "$RIDE2_ROW" | jq -e '.precipitationType == null' >/dev/null || cv_fail "expected second ride precipitationType null got $(printf '%s' "$RIDE2_ROW" | jq -r '.precipitationType')" $LINENO

R1_WX="$(printf '%s' "$RIDE1_ROW" | jq -c '{temperature, windSpeedMph, windDirectionDeg, relativeHumidityPercent, cloudCoverPercent, precipitationType}')"
R2_WX="$(printf '%s' "$RIDE2_ROW" | jq -c '{temperature, windSpeedMph, windDirectionDeg, relativeHumidityPercent, cloudCoverPercent, precipitationType}')"
[ "$R1_WX" = "$R2_WX" ] || cv_fail "expected second ride weather ${R2_WX} to equal first ride weather ${R1_WX}" $LINENO

# Cleanup
cv_step Cleanup "Delete both rides, remove WireMock stub and clear rider location" $LINENO
[ -z "$RIDE1_ID" ] || cv_http DELETE "/api/rides/${RIDE1_ID}" "${AUTH[@]}"
[ -z "$RIDE2_ID" ] || cv_http DELETE "/api/rides/${RIDE2_ID}" "${AUTH[@]}"
[ -z "$STUB_ID" ] || cv_http DELETE "${WIREMOCK_ADMIN_URL}/__admin/mappings/${STUB_ID}"
[ -z "$USER_ID" ] || cv_http PUT /api/users/me/settings '{"locationLabel":null,"latitude":null,"longitude":null}' "${AUTH[@]}"

echo "CODEVALID_TEST_ASSERTION_OK:api_65854899_15"
