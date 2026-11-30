#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Case api_62594327_2: A signed-out visitor who requests the dashboard is rejected
# as unauthenticated (HTTP 401) and receives no dashboard figures.
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)-$$"
TODAY="$(date -u +%Y-%m-%d)"
RIDER_NAME="unauth-dash-${SUFFIX}"
RIDER_PIN="4821"
USER_ID=""
RIDE_ID=""

assert_no_dashboard_figures() {
  local label="$1" body="$2"
  if [ -z "$body" ]; then
    return 0
  fi
  if printf '%s' "$body" | jq -e '
      type == "object" and (
        has("totals") or has("averages") or has("charts") or has("suggestions") or
        has("missingData") or (.totals? != null) or (.averages? != null) or (.charts? != null)
      )
    ' >/dev/null 2>&1; then
    cv_fail "${label}: expected no dashboard figures in body, got ${body}" $LINENO
  fi
  if printf '%s' "$body" | grep -qiE 'currentMonthMiles|yearToDateMiles|allTimeMiles|moneySaved|expenseSummary|totalRideMinutes|mileageByMonth|savingsByMonth'; then
    cv_fail "${label}: response leaked dashboard figure keys: ${body}" $LINENO
  fi
}

# Given
cv_step Given "A signed-up rider with settings and a recorded ride exists so dashboard figures exist in the store" $LINENO

cv_prereq "Sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}"
[ "$CV_HTTP_STATUS" = "201" ] || cv_fail "expected 201 from signup got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO
USER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')"
[ -n "$USER_ID" ] || cv_fail "expected userId in signup response got $CV_HTTP_BODY" $LINENO

cv_prereq "Configure rider settings with mileageRateCents=67, averageCarMpg=25, oilChangePrice=50" $LINENO
cv_http PUT /api/users/me/settings '{"mileageRateCents":67,"averageCarMpg":25,"oilChangePrice":50}' 200 -H "X-User-Id: ${USER_ID}"

cv_prereq "Record a 12.5-mile ride for the rider" $LINENO
cv_http POST /api/rides \
  "{\"rideDateTimeLocal\":\"${TODAY}T08:00:00\",\"miles\":12.5,\"rideMinutes\":45,\"temperature\":65,\"gasPricePerGallon\":3.50,\"weatherUserOverridden\":true}" \
  201 -H "X-User-Id: ${USER_ID}"
RIDE_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId // empty')"
[ -n "$RIDE_ID" ] || cv_fail "expected rideId from record ride got $CV_HTTP_BODY" $LINENO

# When
cv_step When "A signed-out visitor requests the dashboard without authentication (and with an invalid credential header)" $LINENO

cv_http GET /api/dashboard ""
UNAUTH_STATUS="$CV_HTTP_STATUS"
UNAUTH_BODY="$CV_HTTP_BODY"

cv_http GET /api/dashboard "" -H "X-User-Id: invalid"
INVALID_STATUS="$CV_HTTP_STATUS"
INVALID_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "Unauthenticated dashboard requests are rejected with 401 and return no dashboard figures, while the signed-in rider's figures exist" $LINENO

[ "$UNAUTH_STATUS" = "401" ] \
  || cv_fail "expected 401 Unauthorized for signed-out GET /api/dashboard, got ${UNAUTH_STATUS}: ${UNAUTH_BODY}" $LINENO
assert_no_dashboard_figures "signed-out GET /api/dashboard" "$UNAUTH_BODY"

[ "$INVALID_STATUS" = "401" ] \
  || cv_fail "expected 401 Unauthorized for invalid X-User-Id GET /api/dashboard, got ${INVALID_STATUS}: ${INVALID_BODY}" $LINENO
assert_no_dashboard_figures "invalid-header GET /api/dashboard" "$INVALID_BODY"

# Confirm the signed-in rider's dashboard actually has figures that were withheld from signed-out callers.
cv_http GET /api/dashboard "" 200 -H "X-User-Id: ${USER_ID}"
SIGNED_IN_MILES="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.totals.allTimeMiles.miles // empty')"
awk -v m="$SIGNED_IN_MILES" 'BEGIN{exit !(m+0 == 12.5)}' \
  || cv_fail "expected signed-in rider allTimeMiles=12.5 to confirm figures exist, got ${SIGNED_IN_MILES}" $LINENO

# Cleanup
cv_step Cleanup "Delete the seeded ride" $LINENO
if [ -n "$RIDE_ID" ] && [ -n "$USER_ID" ]; then
  cv_http DELETE "/api/rides/${RIDE_ID}" "" -H "X-User-Id: ${USER_ID}" || true
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_62594327_2"
