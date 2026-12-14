#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_3DIGIT_NAME="Rider 3Digit ${SUFFIX}"
PIN_3DIGIT="123"
RIDER_9DIGIT_NAME="Rider 9Digit ${SUFFIX}"
PIN_9DIGIT="123456789"
RIDER_4DIGIT_NAME="Rider 4Digit ${SUFFIX}"
PIN_4DIGIT="1234"
RIDER_8DIGIT_NAME="Rider 8Digit ${SUFFIX}"
PIN_8DIGIT="12345678"
PROBE_PIN="1234"

# Given
cv_step Given "API is healthy and unique rider names are not yet registered" $LINENO
cv_prereq "API healthy" $LINENO
cv_http GET /health 200

cv_prereq "verify rider names are unregistered before test" $LINENO
cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_3DIGIT_NAME" --arg p "$PROBE_PIN" '{name:$n,pin:$p}')"
[ "$CV_HTTP_STATUS" = "401" ] || cv_fail "expected 401 for unregistered 3-digit rider, got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO

cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_9DIGIT_NAME" --arg p "$PROBE_PIN" '{name:$n,pin:$p}')"
[ "$CV_HTTP_STATUS" = "401" ] || cv_fail "expected 401 for unregistered 9-digit rider, got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO

cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_4DIGIT_NAME" --arg p "$PROBE_PIN" '{name:$n,pin:$p}')"
[ "$CV_HTTP_STATUS" = "401" ] || cv_fail "expected 401 for unregistered 4-digit rider, got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO

cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_8DIGIT_NAME" --arg p "$PROBE_PIN" '{name:$n,pin:$p}')"
[ "$CV_HTTP_STATUS" = "401" ] || cv_fail "expected 401 for unregistered 8-digit rider, got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO

# When
cv_step When "submitting signups with 3-digit, 9-digit, 4-digit, and 8-digit PINs" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_3DIGIT_NAME" --arg p "$PIN_3DIGIT" '{name:$n,pin:$p}')"
STATUS_3DIGIT="$CV_HTTP_STATUS"
BODY_3DIGIT="$CV_HTTP_BODY"

cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_9DIGIT_NAME" --arg p "$PIN_9DIGIT" '{name:$n,pin:$p}')"
STATUS_9DIGIT="$CV_HTTP_STATUS"
BODY_9DIGIT="$CV_HTTP_BODY"

cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_4DIGIT_NAME" --arg p "$PIN_4DIGIT" '{name:$n,pin:$p}')"
STATUS_4DIGIT="$CV_HTTP_STATUS"
BODY_4DIGIT="$CV_HTTP_BODY"

cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_8DIGIT_NAME" --arg p "$PIN_8DIGIT" '{name:$n,pin:$p}')"
STATUS_8DIGIT="$CV_HTTP_STATUS"
BODY_8DIGIT="$CV_HTTP_BODY"

# Then
cv_step Then "3-digit and 9-digit PINs are rejected with no user created, while 4-digit and 8-digit PINs succeed" $LINENO
# Assert 3-digit PIN rejection
[ "$STATUS_3DIGIT" = "400" ] || cv_fail "expected 400 for 3-digit PIN, got $STATUS_3DIGIT: $BODY_3DIGIT" $LINENO
CODE_3DIGIT="$(printf '%s' "$BODY_3DIGIT" | jq -r '.code // empty')"
[ "$CODE_3DIGIT" = "validation_failed" ] || cv_fail "expected code 'validation_failed' for 3-digit PIN, got '$CODE_3DIGIT'" $LINENO
if ! printf '%s' "$BODY_3DIGIT" | jq -e '.details[] | select(. == "PIN must be between 4 and 8 characters.")' >/dev/null 2>&1; then
  cv_fail "expected 'PIN must be between 4 and 8 characters.' in details for 3-digit PIN, got $BODY_3DIGIT" $LINENO
fi
if printf '%s' "$BODY_3DIGIT" | jq -e '.userId' >/dev/null 2>&1; then
  cv_fail "expected no userId returned for 3-digit PIN signup, got $BODY_3DIGIT" $LINENO
fi

# Assert 9-digit PIN rejection
[ "$STATUS_9DIGIT" = "400" ] || cv_fail "expected 400 for 9-digit PIN, got $STATUS_9DIGIT: $BODY_9DIGIT" $LINENO
CODE_9DIGIT="$(printf '%s' "$BODY_9DIGIT" | jq -r '.code // empty')"
[ "$CODE_9DIGIT" = "validation_failed" ] || cv_fail "expected code 'validation_failed' for 9-digit PIN, got '$CODE_9DIGIT'" $LINENO
if ! printf '%s' "$BODY_9DIGIT" | jq -e '.details[] | select(. == "PIN must be between 4 and 8 characters.")' >/dev/null 2>&1; then
  cv_fail "expected 'PIN must be between 4 and 8 characters.' in details for 9-digit PIN, got $BODY_9DIGIT" $LINENO
fi
if printf '%s' "$BODY_9DIGIT" | jq -e '.userId' >/dev/null 2>&1; then
  cv_fail "expected no userId returned for 9-digit PIN signup, got $BODY_9DIGIT" $LINENO
fi

# Verify no users were created for 3-digit and 9-digit attempts
cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_3DIGIT_NAME" --arg p "$PROBE_PIN" '{name:$n,pin:$p}')"
[ "$CV_HTTP_STATUS" = "401" ] || cv_fail "expected 401 for 3-digit rider proving user was not created, got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO

cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_9DIGIT_NAME" --arg p "$PROBE_PIN" '{name:$n,pin:$p}')"
[ "$CV_HTTP_STATUS" = "401" ] || cv_fail "expected 401 for 9-digit rider proving user was not created, got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO

# Assert 4-digit PIN signup succeeded
[ "$STATUS_4DIGIT" = "201" ] || cv_fail "expected 201 for 4-digit PIN signup, got $STATUS_4DIGIT: $BODY_4DIGIT" $LINENO
USER_4DIGIT_ID="$(printf '%s' "$BODY_4DIGIT" | jq -r '.userId // empty')"
case "$USER_4DIGIT_ID" in ''|*[!0-9]*) cv_fail "expected numeric userId for 4-digit signup, got '$USER_4DIGIT_ID'" $LINENO ;; esac
[ "$USER_4DIGIT_ID" -gt 0 ] || cv_fail "expected positive userId for 4-digit signup, got $USER_4DIGIT_ID" $LINENO
USER_4DIGIT_NAME="$(printf '%s' "$BODY_4DIGIT" | jq -r '.userName // empty')"
[ "$USER_4DIGIT_NAME" = "$RIDER_4DIGIT_NAME" ] || cv_fail "expected userName '$RIDER_4DIGIT_NAME', got '$USER_4DIGIT_NAME'" $LINENO

# Assert 8-digit PIN signup succeeded
[ "$STATUS_8DIGIT" = "201" ] || cv_fail "expected 201 for 8-digit PIN signup, got $STATUS_8DIGIT: $BODY_8DIGIT" $LINENO
USER_8DIGIT_ID="$(printf '%s' "$BODY_8DIGIT" | jq -r '.userId // empty')"
case "$USER_8DIGIT_ID" in ''|*[!0-9]*) cv_fail "expected numeric userId for 8-digit signup, got '$USER_8DIGIT_ID'" $LINENO ;; esac
[ "$USER_8DIGIT_ID" -gt 0 ] || cv_fail "expected positive userId for 8-digit signup, got $USER_8DIGIT_ID" $LINENO
USER_8DIGIT_NAME="$(printf '%s' "$BODY_8DIGIT" | jq -r '.userName // empty')"
[ "$USER_8DIGIT_NAME" = "$RIDER_8DIGIT_NAME" ] || cv_fail "expected userName '$RIDER_8DIGIT_NAME', got '$USER_8DIGIT_NAME'" $LINENO

# Distinct user IDs
[ "$USER_4DIGIT_ID" != "$USER_8DIGIT_ID" ] || cv_fail "expected distinct user IDs, but both got $USER_4DIGIT_ID" $LINENO

# Verify both successful users can authenticate via identify
cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_4DIGIT_NAME" --arg p "$PIN_4DIGIT" '{name:$n,pin:$p}')"
[ "$CV_HTTP_STATUS" = "200" ] || cv_fail "expected identify for 4-digit rider to return 200, got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO
ID_4="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')"
[ "$ID_4" = "$USER_4DIGIT_ID" ] || cv_fail "expected identify userId $USER_4DIGIT_ID, got '$ID_4'" $LINENO

cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_8DIGIT_NAME" --arg p "$PIN_8DIGIT" '{name:$n,pin:$p}')"
[ "$CV_HTTP_STATUS" = "200" ] || cv_fail "expected identify for 8-digit rider to return 200, got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO
ID_8="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')"
[ "$ID_8" = "$USER_8DIGIT_ID" ] || cv_fail "expected identify userId $USER_8DIGIT_ID, got '$ID_8'" $LINENO

# Cleanup
cv_step Cleanup "no user delete endpoint exists; riders use unique suffixed names" $LINENO
echo "left users $USER_4DIGIT_ID and $USER_8DIGIT_ID in place; no DELETE route for users"

echo "CODEVALID_TEST_ASSERTION_OK:api_59612528_6"
