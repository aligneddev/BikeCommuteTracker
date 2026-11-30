#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
WIREMOCK_ADMIN_URL="${WIREMOCK_ADMIN_URL:-http://wiremock:8080}"
CASE_ID="api_81216112_24"
SUFFIX="$(date +%s%N)"
RIDER_NAME="wx-override-${SUFFIX}"
RIDER_PIN="1234"
LAT=45.52
LON=-122.68
RIDE_DATE="2026-06-15"
RIDE_DT="${RIDE_DATE}T10:00:00"
MAPPING_ID=""
RIDE_ID=""
AUTH=()

wm_add_weather_mapping() {
  local body
  body=$(jq -n --arg d "$RIDE_DATE" '{
    priority: 1,
    request: {
      method: "GET",
      urlPath: "/v1/archive",
      queryParameters: {
        "start_date": {equalTo: $d},
        "end_date": {equalTo: $d}
      }
    },
    response: {
      status: 200,
      headers: {"Content-Type": "application/json"},
      jsonBody: {
        hourly: {
          time: [
            ($d + "T00:00"),
            ($d + "T10:00"),
            ($d + "T23:00")
          ],
          temperature_2m: [60.0, 70.0, 58.0],
          wind_speed_10m: [5.0, 12.5, 4.0],
          wind_direction_10m: [90, 180, 270],
          relative_humidity_2m: [70, 80, 85],
          cloud_cover: [20, 60, 90],
          weather_code: [0, 0, 0],
          precipitation: [0.0, 0.0, 0.0],
          snowfall: [0.0, 0.0, 0.0]
        }
      }
    }
  }')
  command curl -sS -f -X POST "$WIREMOCK_ADMIN_URL/__admin/mappings" -H 'Content-Type: application/json' --data "$body" | jq -r '.id'
}

# Given
cv_step Given "a rider with configured location and Open-Meteo archive stub returning weather data" $LINENO

cv_prereq "create WireMock stub for Open-Meteo archive on $RIDE_DATE" $LINENO
MAPPING_ID="$(wm_add_weather_mapping)"
[ -n "$MAPPING_ID" ] && [ "$MAPPING_ID" != "null" ] || cv_fail "failed to register WireMock mapping for Open-Meteo" $LINENO

cv_prereq "sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 201
RIDER_ID="$(jq -r '.userId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$RIDER_ID" ] || cv_fail "expected userId in signup response got ${CV_HTTP_BODY}" $LINENO
AUTH=(-H "X-User-Id: ${RIDER_ID}")

cv_prereq "configure rider location lat=${LAT} lon=${LON}" $LINENO
cv_http PUT /api/users/me/settings "$(jq -nc --argjson lat "$LAT" --argjson lon "$LON" '{latitude:$lat,longitude:$lon}')" 200 "${AUTH[@]}"

# When
cv_step When "rider saves a ride submitting temperature 55 and blank humidity, leaving other weather fields out" $LINENO
RECORD_BODY="$(jq -nc \
  --arg dt "$RIDE_DT" \
  --argjson mi 5.0 \
  --argjson temp 55 \
  '{rideDateTimeLocal:$dt,miles:$mi,temperature:$temp,relativeHumidityPercent:null}')"
cv_http POST /api/rides "$RECORD_BODY" 201 "${AUTH[@]}"
RIDE_ID="$(jq -r '.rideId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$RIDE_ID" ] && [ "$RIDE_ID" != "0" ] || cv_fail "expected rideId in response got ${CV_HTTP_BODY}" $LINENO

# Then
cv_step Then "saved ride keeps temperature 55 and blank humidity, fills other fields from lookup, and marks overrides" $LINENO
cv_http GET "/api/rides/history?page=1&pageSize=25" 200 "${AUTH[@]}"
RIDE_ROW="$(jq -c --argjson id "$RIDE_ID" '.rides[] | select(.rideId == $id)' <<<"$CV_HTTP_BODY")"
[ -n "$RIDE_ROW" ] || cv_fail "expected ride ${RIDE_ID} in ride history got ${CV_HTTP_BODY}" $LINENO

# Temperature submitted by rider (55) must be preserved, not overwritten by looked-up 70
jq -e '.temperature == 55 or .temperature == 55.0' <<<"$RIDE_ROW" >/dev/null \
  || cv_fail "expected temperature 55 got $(jq -r '.temperature' <<<"$RIDE_ROW")" $LINENO

# Blank humidity submitted by rider must remain blank/null, not overwritten by looked-up 80
jq -e '.relativeHumidityPercent == null' <<<"$RIDE_ROW" >/dev/null \
  || cv_fail "expected relativeHumidityPercent null (blank submitted) got $(jq -r '.relativeHumidityPercent' <<<"$RIDE_ROW")" $LINENO

# Unsubmitted fields must be filled from lookup
jq -e '.windSpeedMph == 12.5' <<<"$RIDE_ROW" >/dev/null \
  || cv_fail "expected windSpeedMph 12.5 from lookup got $(jq -r '.windSpeedMph' <<<"$RIDE_ROW")" $LINENO
jq -e '.windDirectionDeg == 180' <<<"$RIDE_ROW" >/dev/null \
  || cv_fail "expected windDirectionDeg 180 from lookup got $(jq -r '.windDirectionDeg' <<<"$RIDE_ROW")" $LINENO
jq -e '.cloudCoverPercent == 60' <<<"$RIDE_ROW" >/dev/null \
  || cv_fail "expected cloudCoverPercent 60 from lookup got $(jq -r '.cloudCoverPercent' <<<"$RIDE_ROW")" $LINENO

# Rider-submitted values must be marked as overrides
jq -e '.weatherUserOverridden == true' <<<"$RIDE_ROW" >/dev/null \
  || cv_fail "expected weatherUserOverridden true got $(jq -r '.weatherUserOverridden' <<<"$RIDE_ROW")" $LINENO

# Cleanup
cv_step Cleanup "delete the recorded ride and WireMock mapping" $LINENO
if [ -n "$RIDE_ID" ]; then
  cv_http DELETE "/api/rides/${RIDE_ID}" "${AUTH[@]}" || true
fi
if [ -n "$MAPPING_ID" ]; then
  command curl -sS -X DELETE "$WIREMOCK_ADMIN_URL/__admin/mappings/${MAPPING_ID}" || true
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_81216112_24"
