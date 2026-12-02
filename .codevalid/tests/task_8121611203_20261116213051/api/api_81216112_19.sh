#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
WIREMOCK_ADMIN_URL="${WIREMOCK_ADMIN_URL:-http://wiremock:8080}"
CASE_ID="api_81216112_19"
SUFFIX="$(date +%s%N)"
RIDER_NAME="prem-gas-${SUFFIX}"
RIDER_PIN="1234"
PREMIUM_PRICE="3.8765"
EIA_PATH="/v2/petroleum/pri/gnd/data"

OFFSET_WEEKS=$(( (SUFFIX / 1000) % 2000 + 100 ))
BASE_TUESDAY="2026-01-06"
RIDE_DATE="$(date -u -d "$BASE_TUESDAY - $(( OFFSET_WEEKS * 7 )) days" +%Y-%m-%d)"
EIA_PERIOD="$(date -u -d "$RIDE_DATE - 1 days" +%Y-%m-%d)"
MAPPING_ID=""
RIDE_ID=""
AUTH=()

wm_add_mapping() {
  local body
  body=$(jq -n --arg v "$PREMIUM_PRICE" --arg end_value "$RIDE_DATE" --arg period "$EIA_PERIOD" --arg path "$EIA_PATH" '{
    priority: 1,
    request: {
      method: "GET",
      urlPath: $path,
      queryParameters: {
        "facets[duoarea][]": {equalTo: "NUS"},
        "facets[product][]": {equalTo: "EPMP"},
        "frequency": {equalTo: "weekly"},
        "end": {equalTo: $end_value}
      }
    },
    response: {
      status: 200,
      headers: {"Content-Type": "application/json"},
      jsonBody: {
        response: {
          data: [
            { period: $period, duoarea: "NUS", product: "EPMP", value: $v, units: "$/GAL" }
          ]
        }
      }
    }
  }')
  command curl -sS -f -X POST "$WIREMOCK_ADMIN_URL/__admin/mappings" -H 'Content-Type: application/json' --data "$body" | jq -r '.id'
}

# Given
cv_step Given "a Premium-grade rider with EIA key and EIA stub returning weekly price 3.8765 for Tuesday $RIDE_DATE" $LINENO

cv_prereq "create WireMock stub for EIA Premium gas price" $LINENO
MAPPING_ID="$(wm_add_mapping)"
[ -n "$MAPPING_ID" ] && [ "$MAPPING_ID" != "null" ] || cv_fail "failed to register WireMock mapping for EIA" $LINENO

cv_prereq "sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 201
RIDER_ID="$(jq -r '.userId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$RIDER_ID" ] || cv_fail "expected userId in signup response got ${CV_HTTP_BODY}" $LINENO
AUTH=(-H "X-User-Id: ${RIDER_ID}")

cv_prereq "set rider gas grade to Premium and provide EIA API key" $LINENO
cv_http PUT /api/users/me/settings '{"gasGrade":"Premium","eiaGasApiKey":"test-eia-key"}' 200 "${AUTH[@]}"
SAVED_GRADE="$(jq -r '.settings.gasGrade // empty' <<<"$CV_HTTP_BODY")"
[ "$SAVED_GRADE" = "Premium" ] || cv_fail "expected saved gasGrade Premium got ${SAVED_GRADE}" $LINENO

cv_prereq "fetch pre-filled gas price lookup for ride date $RIDE_DATE" $LINENO
cv_http GET "/api/rides/gas-price?date=${RIDE_DATE}" 200 "${AUTH[@]}"
PRICE="$(jq -r '.pricePerGallon // empty' <<<"$CV_HTTP_BODY")"
GRADE="$(jq -r '.grade // empty' <<<"$CV_HTTP_BODY")"
AVAILABLE="$(jq -r '.isAvailable' <<<"$CV_HTTP_BODY")"
[ "$AVAILABLE" = "true" ] || cv_fail "expected gas price lookup isAvailable true got ${AVAILABLE}" $LINENO
[ "$GRADE" = "Premium" ] || cv_fail "expected lookup grade Premium got ${GRADE}" $LINENO
jq -en --argjson a "$PRICE" --argjson b "$PREMIUM_PRICE" '$a == $b' >/dev/null \
  || cv_fail "expected pre-filled gas price ${PREMIUM_PRICE} got ${PRICE}" $LINENO

# When
cv_step When "rider saves a ride dated Tuesday $RIDE_DATE with pre-filled gas price 3.8765" $LINENO
RIDE_DT="${RIDE_DATE}T08:30:00"
RECORD_BODY="$(jq -nc \
  --arg dt "$RIDE_DT" \
  --argjson mi 12.5 \
  --argjson gp "$PREMIUM_PRICE" \
  '{rideDateTimeLocal:$dt,miles:$mi,gasPricePerGallon:$gp}')"
cv_http POST /api/rides "$RECORD_BODY" 201 "${AUTH[@]}"
RIDE_ID="$(jq -r '.rideId // empty' <<<"$CV_HTTP_BODY")"
[ -n "$RIDE_ID" ] && [ "$RIDE_ID" != "0" ] || cv_fail "expected rideId in response got ${CV_HTTP_BODY}" $LINENO

# Then
cv_step Then "saved ride stores gas price 3.8765 to 4 decimals" $LINENO
cv_http GET "/api/rides/history?page=1&pageSize=25" 200 "${AUTH[@]}"
RIDE_ROW="$(jq -c --argjson id "$RIDE_ID" '.rides[] | select(.rideId == $id)' <<<"$CV_HTTP_BODY")"
[ -n "$RIDE_ROW" ] || cv_fail "expected ride ${RIDE_ID} in ride history got ${CV_HTTP_BODY}" $LINENO

SAVED_GAS_PRICE="$(jq -r '.gasPricePerGallon' <<<"$RIDE_ROW")"
jq -en --argjson a "$SAVED_GAS_PRICE" --argjson b "$PREMIUM_PRICE" '$a == $b' >/dev/null \
  || cv_fail "expected stored gasPricePerGallon ${PREMIUM_PRICE} got ${SAVED_GAS_PRICE}" $LINENO

# Cleanup
cv_step Cleanup "delete the recorded ride and WireMock mapping" $LINENO
if [ -n "$RIDE_ID" ]; then
  cv_http DELETE "/api/rides/${RIDE_ID}" "${AUTH[@]}" || true
fi
if [ -n "$MAPPING_ID" ]; then
  command curl -sS -X DELETE "$WIREMOCK_ADMIN_URL/__admin/mappings/${MAPPING_ID}" || true
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_81216112_19"
