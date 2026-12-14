#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="Rider NonDigit ${SUFFIX}"
INVALID_PIN="12a4"
VALID_PIN="1234"

# Given
cv_step Given "API is healthy and unique rider name is unregistered" $LINENO
cv_prereq "API healthy" $LINENO
cv_http GET /health 200
cv_prereq "rider name is not registered yet (identify rejects it)" $LINENO
cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_NAME" --arg p "$VALID_PIN" '{name:$n,pin:$p}')"
if [ "$CV_HTTP_STATUS" = "200" ]; then
  cv_fail "expected unique name to be unregistered before signup, identify returned 200: $CV_HTTP_BODY" $LINENO
fi

# When
cv_step When "POST /api/users/signup with a valid name and non-digit PIN '12a4'" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$INVALID_PIN" '{name:$n,pin:$p}')"
SIGNUP_STATUS="$CV_HTTP_STATUS"
SIGNUP_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "signup is rejected with a message on the PIN field and no user is created" $LINENO
[ "$SIGNUP_STATUS" = "400" ] || cv_fail "expected 400 Bad Request for non-digit PIN, got $SIGNUP_STATUS: $SIGNUP_BODY" $LINENO

ERROR_CODE="$(printf '%s' "$SIGNUP_BODY" | jq -r '.code // empty')"
[ "$ERROR_CODE" = "validation_failed" ] || cv_fail "expected error code 'validation_failed', got '$ERROR_CODE'" $LINENO

if ! printf '%s' "$SIGNUP_BODY" | jq -e '.details[] | select(. == "PIN must contain only numeric characters.")' >/dev/null 2>&1; then
  cv_fail "expected 'PIN must contain only numeric characters.' in details, got $SIGNUP_BODY" $LINENO
fi

if printf '%s' "$SIGNUP_BODY" | jq -e '.userId' >/dev/null 2>&1; then
  cv_fail "expected no userId returned for rejected signup, got $SIGNUP_BODY" $LINENO
fi

# Verify no user was created: identify still fails for this name
cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER_NAME" --arg p "$VALID_PIN" '{name:$n,pin:$p}')"
[ "$CV_HTTP_STATUS" = "401" ] || cv_fail "expected 401 Unauthorized for unregistered user, got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO

# Prove that no user record exists with this name: signup with a valid PIN succeeds (would fail with 409 Conflict if user existed)
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER_NAME" --arg p "$VALID_PIN" '{name:$n,pin:$p}')"
[ "$CV_HTTP_STATUS" = "201" ] || cv_fail "expected 201 Created from subsequent valid signup, got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO
CREATED_USER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')"

# Cleanup
cv_step Cleanup "no user delete endpoint exists; rider uses unique suffixed name" $LINENO
echo "left user $CREATED_USER_ID ($RIDER_NAME) in place; no DELETE route for users"

echo "CODEVALID_TEST_ASSERTION_OK:api_59612528_5"
