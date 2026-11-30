#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
WIREMOCK_ADMIN_URL="${WIREMOCK_ADMIN_URL:-http://wiremock:8080}"
CASE_ID="api_47116433_11"
STUB_DIR="${CODEVALID_ROOT:-.}/.codevalid/wiremock/mappings/cases/${CASE_ID}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="cv-rider-11-${SUFFIX}"
RIDER_PIN="4711"
EIA_KEY="cv-api47116433-11-eia-key"
REGULAR_PRICE="3.4567"
PREMIUM_PRICE="4.8901"
RIDE_ID=""

wiremock_admin_import_mappings() {
  local dir="$1" f
  if [ -d "$dir" ]; then
    for f in "$dir"/*.json; do
      [ -e "$f" ] || continue
      command curl -sS -f -o /dev/null -X POST "$WIREMOCK_ADMIN_URL/__admin/mappings" \
        -H 'Content-Type: application/json' --data-binary @"$f" \
        || { echo "wiremock import failed: $f" >&2; return 1; }
    done
  else
    local reg_body prem_body
    reg_body=$(jq -n --arg k "$EIA_KEY" --arg v "$REGULAR_PRICE" '{
      priority: 1,
      request: { method: "GET", urlPath: "/v2/petroleum/pri/gnd/data",
        queryParameters: { "api_key": {equalTo: $k}, "facets[product][]": {equalTo: "EPMR"}, "frequency": {equalTo: "weekly"} } },
      response: { status: 200, headers: {"Content-Type": "application/json"},
        jsonBody: { response: { data: [ { period: "2026-05-11", value: $v } ] } } }
    }')
    prem_body=$(jq -n --arg k "$EIA_KEY" --arg v "$PREMIUM_PRICE" '{
      priority: 1,
      request: { method: "GET", urlPath: "/v2/petroleum/pri/gnd/data",
        queryParameters: { "api_key": {equalTo: $k}, "facets[product][]": {equalTo: "EPMP"}, "frequency": {equalTo: "weekly"} } },
      response: { status: 200, headers: {"Content-Type": "application/json"},
        jsonBody: { response: { data: [ { period: "2026-05-18", value: $v } ] } } }
    }')
    command curl -sS -f -o /dev/null -X POST "$WIREMOCK_ADMIN_URL/__admin/mappings" -H 'Content-Type: application/json' --data "$reg_body"
    command curl -sS -f -o /dev/null -X POST "$WIREMOCK_ADMIN_URL/__admin/mappings" -H 'Content-Type: application/json' --data "$prem_body"
  fi
}

# Unique past dates across different weeks
OFFSET_WEEKS=$(( (10#${SUFFIX: -6} % 1000) + 100 ))
BASE_SUNDAY="2026-01-04"
WEEK_1="$(date -u -d "$BASE_SUNDAY - $(( OFFSET_WEEKS * 7 )) days" +%Y-%m-%d)"
RIDE_DATE_1="$(date -u -d "$WEEK_1 + 2 days" +%Y-%m-%d)"
WEEK_2="$(date -u -d "$WEEK_1 - 14 days" +%Y-%m-%d)"
LOOKUP_DATE_2="$(date -u -d "$WEEK_2 + 2 days" +%Y-%m-%d)"

# Given
cv_step Given "rider with Regular grade records a ride with a stored gas price" $LINENO
cv_prereq "import EIA WireMock stubs for ${CASE_ID}" $LINENO
wiremock_admin_import_mappings "$STUB_DIR" || cv_fail "failed to import WireMock stubs" $LINENO

cv_prereq "sign up and identify rider" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 201
RIDER_ID=$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')
[ -n "$RIDER_ID" ] || cv_fail "expected userId in signup response got: $CV_HTTP_BODY" $LINENO
cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_NAME" --arg p "$RIDER_PIN" '{name:$n,pin:$p}')" 200
[ "$(printf '%s' "$CV_HTTP_BODY" | jq -r '.authorized')" = "true" ] || cv_fail "expected identify authorized=true" $LINENO
AUTH=(-H "X-User-Id: ${RIDER_ID}")

cv_prereq "save settings with Regular grade and EIA API key" $LINENO
cv_http PUT /api/users/me/settings "$(jq -nc --arg k "$EIA_KEY" '{averageCarMpg:30,eiaGasApiKey:$k,gasGrade:"Regular"}')" 200 "${AUTH[@]}"

cv_prereq "look up gas price for date $RIDE_DATE_1 under Regular grade" $LINENO
cv_http GET "/api/rides/gas-price?date=${RIDE_DATE_1}" 200 "${AUTH[@]}"
[ "$(printf '%s' "$CV_HTTP_BODY" | jq -r '.isAvailable')" = "true" ] || cv_fail "expected isAvailable=true for initial lookup" $LINENO
[ "$(printf '%s' "$CV_HTTP_BODY" | jq -r '.grade')" = "Regular" ] || cv_fail "expected initial lookup grade=Regular" $LINENO
INITIAL_PRICE="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.pricePerGallon')"
jq -en --argjson a "$INITIAL_PRICE" --argjson e "$REGULAR_PRICE" '$a == $e' >/dev/null \
  || cv_fail "expected Regular price ${REGULAR_PRICE} got ${INITIAL_PRICE}" $LINENO

cv_prereq "record ride on $RIDE_DATE_1 with stored gas price" $LINENO
RIDE_PAYLOAD="$(jq -nc --arg dt "${RIDE_DATE_1}T08:00:00" --argjson p "$INITIAL_PRICE" '{rideDateTimeLocal:$dt,miles:15,gasPricePerGallon:$p,note:"Stored regular ride"}')"
cv_http POST /api/rides "$RIDE_PAYLOAD" 201 "${AUTH[@]}"
RIDE_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId // empty') rescue empty"
RIDE_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId // empty')"
[ -n "$RIDE_ID" ] || cv_fail "expected rideId from record ride got: $CV_HTTP_BODY" $LINENO

# When
cv_step When "rider switches to Premium and saves, then looks up gas price for date $LOOKUP_DATE_2 in the same session" $LINENO
cv_http PUT /api/users/me/settings '{"gasGrade":"Premium"}' 200 "${AUTH[@]}"
[ "$(printf '%s' "$CV_HTTP_BODY" | jq -r '.settings.gasGrade')" = "Premium" ] || cv_fail "expected saved gasGrade=Premium" $LINENO

cv_http GET "/api/rides/gas-price?date=${LOOKUP_DATE_2}" 200 "${AUTH[@]}"
LOOKUP_2_STATUS="$CV_HTTP_STATUS"
LOOKUP_2_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "next lookup uses Premium without a restart and stored ride gas price is unchanged" $LINENO
[ "$LOOKUP_2_STATUS" = "200" ] || cv_fail "expected 200 from next gas price lookup got $LOOKUP_2_STATUS" $LINENO
[ "$(printf '%s' "$LOOKUP_2_BODY" | jq -r '.isAvailable')" = "true" ] || cv_fail "expected isAvailable=true for premium lookup got: $LOOKUP_2_BODY" $LINENO
[ "$(printf '%s' "$LOOKUP_2_BODY" | jq -r '.grade')" = "Premium" ] || cv_fail "expected grade=Premium for next lookup got: $LOOKUP_2_BODY" $LINENO
LOOKUP_2_PRICE="$(printf '%s' "$LOOKUP_2_BODY" | jq -r '.pricePerGallon')"
jq -en --argjson a "$LOOKUP_2_PRICE" --argjson e "$PREMIUM_PRICE" '$a == $e' >/dev/null \
  || cv_fail "expected Premium price ${PREMIUM_PRICE} got ${LOOKUP_2_PRICE}" $LINENO

cv_prereq "verify earlier ride stored gas price is unchanged" $LINENO
cv_http GET /api/rides/history "" 200 "${AUTH[@]}"
EARLIER_RIDE_GAS="$(printf '%s' "$CV_HTTP_BODY" | jq -r --arg id "$RIDE_ID" '.rides[] | select(.rideId == ($id|tonumber)) | .gasPricePerGallon')"
[ -n "$EARLIER_RIDE_GAS" ] && [ "$EARLIER_RIDE_GAS" != "null" ] || cv_fail "earlier ride not found in history" $LINENO
jq -en --argjson a "$EARLIER_RIDE_GAS" --argjson e "$REGULAR_PRICE" '$a == $e' >/dev/null \
  || cv_fail "expected earlier ride gas price to remain ${REGULAR_PRICE} got ${EARLIER_RIDE_GAS}" $LINENO

# Cleanup
cv_step Cleanup "delete recorded ride" $LINENO
if [ -n "$RIDE_ID" ]; then
  cv_http DELETE "/api/rides/${RIDE_ID}" "" 200 "${AUTH[@]}" || true
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_47116433_11"
