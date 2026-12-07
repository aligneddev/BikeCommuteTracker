#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Scenario api_97504182_2: Week key follows Sunday–Saturday boundaries of the CSV local date.
# A rider imports rides dated 2026-03-07 (Saturday) and 2026-03-08 (Sunday).
# The Saturday ride gets the price for the week starting 2026-03-01 and the Sunday ride gets
# the price for the week starting 2026-03-08. Each week is resolved by its own lookup, and
# the date is taken as written in the CSV with no UTC shift.

BASE_URL="${BASE_URL:-http://app:6713}"
WIREMOCK_ADMIN_URL="${WIREMOCK_ADMIN_URL:-http://wiremock:8080}"
CASE_ID="api_97504182_2"
SUFFIX="$(date +%s%N)"

RIDER_ID=""
STUB_IDS=()
RIDE_IDS=()

remove_stubs() {
  local sid rid
  if [ -n "$RIDER_ID" ]; then
    for rid in "${RIDE_IDS[@]}"; do
      command curl -sS -o /dev/null -X DELETE -H "X-User-Id: ${RIDER_ID}" "$BASE_URL/api/rides/${rid}" || true
    done
  fi
  for sid in "${STUB_IDS[@]}"; do
    command curl -sS -o /dev/null -X DELETE "$WIREMOCK_ADMIN_URL/__admin/mappings/$sid" || true
  done
}
trap remove_stubs EXIT

wm_add_stub() {
  local resp id
  resp="$(command curl -sS -X POST "$WIREMOCK_ADMIN_URL/__admin/mappings" \
    -H 'Content-Type: application/json' --data-binary "$1")" || return 1
  id="$(printf '%s' "$resp" | jq -r '.id // empty')"
  [ -n "$id" ] || return 1
  STUB_IDS+=("$id")
}

wm_find_requests() {
  command curl -sS -X POST "$WIREMOCK_ADMIN_URL/__admin/requests/find" \
    -H 'Content-Type: application/json' --data-binary "$1"
}

week_regex() {
  local s="$1" i out=""
  for i in 0 1 2 3 4 5 6; do
    out="${out}${out:+|}$(date -u -d "$s +$i days" +%F)"
  done
  printf '(%s)' "$out"
}

# ---------------------------------------------------------------------------
# Given
cv_step Given "Rider with EIA API key, WireMock stubs for Saturday and Sunday weeks, and previewed CSV" $LINENO

DATE_SAT="2026-03-07"
DATE_SUN="2026-03-08"
WEEK_SAT="2026-03-01"
WEEK_SUN="2026-03-08"
PRICE_SAT_WEEK="3.2500"
PRICE_SUN_WEEK="3.7500"
EIA_KEY="cv-eia-${SUFFIX}"

cv_prereq "Register WireMock EIA gas price stub for week starting 2026-03-01" $LINENO
STUB_1="$(jq -n --arg key "$EIA_KEY" --arg re "$(week_regex "$WEEK_SAT")" --arg price "$PRICE_SAT_WEEK" --arg period "$WEEK_SAT" '{
  priority: 1,
  request: {
    method: "GET",
    urlPath: "/v2/petroleum/pri/gnd/data",
    queryParameters: {
      api_key: { equalTo: $key },
      end: { matches: $re }
    }
  },
  response: {
    status: 200,
    headers: { "Content-Type": "application/json" },
    jsonBody: {
      response: {
        data: [
          { period: $period, value: $price }
        ]
      }
    }
  }
}')"
wm_add_stub "$STUB_1" || cv_fail "failed to register WireMock EIA stub for week $WEEK_SAT" $LINENO

cv_prereq "Register WireMock EIA gas price stub for week starting 2026-03-08" $LINENO
STUB_2="$(jq -n --arg key "$EIA_KEY" --arg re "$(week_regex "$WEEK_SUN")" --arg price "$PRICE_SUN_WEEK" --arg period "$WEEK_SUN" '{
  priority: 1,
  request: {
    method: "GET",
    urlPath: "/v2/petroleum/pri/gnd/data",
    queryParameters: {
      api_key: { equalTo: $key },
      end: { matches: $re }
    }
  },
  response: {
    status: 200,
    headers: { "Content-Type": "application/json" },
    jsonBody: {
      response: {
        data: [
          { period: $period, value: $price }
        ]
      }
    }
  }
}')"
wm_add_stub "$STUB_2" || cv_fail "failed to register WireMock EIA stub for week $WEEK_SUN" $LINENO

cv_prereq "Sign up rider" $LINENO
cv_http POST /api/users/signup "$(jq -n --arg n "rider-week-${SUFFIX}" '{name: $n, pin: "1234"}')" 201
RIDER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')"
[[ "$RIDER_ID" =~ ^[0-9]+$ ]] || cv_fail "expected numeric userId from signup got '$RIDER_ID'" $LINENO
AUTH=(-H "X-User-Id: ${RIDER_ID}")

cv_prereq "Configure rider settings with EIA API key" $LINENO
SETTINGS="$(jq -n --arg ek "$EIA_KEY" '{averageCarMpg: 28, gasGrade: "Regular", eiaGasApiKey: $ek}')"
cv_http PUT /api/users/me/settings "$SETTINGS" 200 "${AUTH[@]}"

cv_prereq "Preview CSV import containing Saturday 2026-03-07 and Sunday 2026-03-08" $LINENO
CSV="Date,Miles,Time,Notes
${DATE_SAT},10.5,45,Saturday ride week of 2026-03-01
${DATE_SUN},14.0,55,Sunday ride week of 2026-03-08
"
CSV_B64="$(printf '%s' "$CSV" | base64 -w0)"
cv_http POST /api/imports/preview "$(jq -n --arg f "rides-${SUFFIX}.csv" --arg c "$CSV_B64" '{fileName: $f, contentBase64: $c}')" 200 "${AUTH[@]}"
JOB_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.importJobId // empty')"
VALID_ROWS="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.validRows')"
[[ "$JOB_ID" =~ ^[0-9]+$ ]] || cv_fail "expected numeric importJobId from preview got $CV_HTTP_BODY" $LINENO
[ "$VALID_ROWS" = "2" ] || cv_fail "expected 2 valid rows in preview got $VALID_ROWS" $LINENO

# ---------------------------------------------------------------------------
# When
cv_step When "Start the previewed CSV import" $LINENO
cv_http POST /api/imports/start "$(jq -n --argjson id "$JOB_ID" '{importJobId: $id, overrideAllDuplicates: false, resolutions: []}')" 202 "${AUTH[@]}"

# ---------------------------------------------------------------------------
# Then
cv_step Then "Each ride receives gas price from its Sunday-Saturday week and dates have no UTC shift" $LINENO

STATUS=""
for _ in $(seq 1 60); do
  cv_http GET "/api/imports/${JOB_ID}/status" 200 "${AUTH[@]}"
  STATUS="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.status')"
  case "$STATUS" in completed|failed|cancelled) break ;; esac
  sleep 1
done
[ "$STATUS" = "completed" ] || cv_fail "expected import status completed got $STATUS ($CV_HTTP_BODY)" $LINENO
[ "$(printf '%s' "$CV_HTTP_BODY" | jq -r '.importedRows')" = "2" ] \
  || cv_fail "expected 2 imported rows got $(printf '%s' "$CV_HTTP_BODY" | jq -c .)" $LINENO

cv_http GET "/api/rides/history?from=2026-03-01&to=2026-03-15&pageSize=50" 200 "${AUTH[@]}"
HISTORY="$CV_HTTP_BODY"
TOTAL_RIDES="$(printf '%s' "$HISTORY" | jq '.rides | length')"
[ "$TOTAL_RIDES" = "2" ] || cv_fail "expected 2 rides in history got $TOTAL_RIDES" $LINENO
mapfile -t RIDE_IDS < <(printf '%s' "$HISTORY" | jq -r '.rides[].rideId')

RIDE_SAT="$(printf '%s' "$HISTORY" | jq -c --arg d "$DATE_SAT" '[.rides[] | select(.rideDateTimeLocal | startswith($d))][0]')"
[ "$RIDE_SAT" != "null" ] || cv_fail "expected imported ride with local date $DATE_SAT (no UTC shift) got none" $LINENO

GOT_SAT_PRICE="$(printf '%s' "$RIDE_SAT" | jq -r '.gasPricePerGallon')"
[ "$GOT_SAT_PRICE" != "null" ] && jq -en --argjson g "$GOT_SAT_PRICE" --argjson w "$PRICE_SAT_WEEK" '$g == $w' >/dev/null \
  || cv_fail "expected Saturday ride ($DATE_SAT) gasPricePerGallon $PRICE_SAT_WEEK (week starting $WEEK_SAT) got $GOT_SAT_PRICE" $LINENO

RIDE_SUN="$(printf '%s' "$HISTORY" | jq -c --arg d "$DATE_SUN" '[.rides[] | select(.rideDateTimeLocal | startswith($d))][0]')"
[ "$RIDE_SUN" != "null" ] || cv_fail "expected imported ride with local date $DATE_SUN (no UTC shift) got none" $LINENO

GOT_SUN_PRICE="$(printf '%s' "$RIDE_SUN" | jq -r '.gasPricePerGallon')"
[ "$GOT_SUN_PRICE" != "null" ] && jq -en --argjson g "$GOT_SUN_PRICE" --argjson w "$PRICE_SUN_WEEK" '$g == $w' >/dev/null \
  || cv_fail "expected Sunday ride ($DATE_SUN) gasPricePerGallon $PRICE_SUN_WEEK (week starting $WEEK_SUN) got $GOT_SUN_PRICE" $LINENO

cv_prereq "Verify external EIA lookup calls were made per distinct Sunday-Saturday week" $LINENO
EIA_REQS="$(wm_find_requests "$(jq -n --arg k "$EIA_KEY" '{method: "GET", urlPath: "/v2/petroleum/pri/gnd/data", queryParameters: {api_key: {equalTo: $k}}}')")"
echo "EIA requests: $(printf '%s' "$EIA_REQS" | jq -c '[.requests[].url]')"

TOTAL_CALLS="$(printf '%s' "$EIA_REQS" | jq '[.requests[]] | length')"
[ "$TOTAL_CALLS" = "2" ] || cv_fail "expected exactly 2 EIA calls (one per week) got $TOTAL_CALLS" $LINENO

RE_SAT="$(week_regex "$WEEK_SAT")"
N_SAT="$(printf '%s' "$EIA_REQS" | jq --arg re "end=${RE_SAT}" '[.requests[] | select(.url | test($re))] | length')"
[ "$N_SAT" = "1" ] || cv_fail "expected exactly 1 EIA gas lookup for week $WEEK_SAT got $N_SAT" $LINENO

RE_SUN="$(week_regex "$WEEK_SUN")"
N_SUN="$(printf '%s' "$EIA_REQS" | jq --arg re "end=${RE_SUN}" '[.requests[] | select(.url | test($re))] | length')"
[ "$N_SUN" = "1" ] || cv_fail "expected exactly 1 EIA gas lookup for week $WEEK_SUN got $N_SUN" $LINENO

# ---------------------------------------------------------------------------
# Cleanup
cv_step Cleanup "Delete imported rides and remove WireMock stubs" $LINENO
for rid in "${RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/${rid}" "${AUTH[@]}"
done
RIDE_IDS=()
remove_stubs
STUB_IDS=()

echo "CODEVALID_TEST_ASSERTION_OK:api_97504182_2"
