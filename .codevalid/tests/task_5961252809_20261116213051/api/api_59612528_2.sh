#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER1_NAME="Rider Alpha ${SUFFIX}"
RIDER1_PIN="482913"
RIDER2_NAME="Rider Beta ${SUFFIX}"
RIDER2_PIN="719352"

# Given
cv_step Given "two unique rider names not yet registered and valid PINs" $LINENO
cv_prereq "API healthy" $LINENO
cv_http GET /health 200
cv_prereq "first rider name is not registered yet (identify rejects it)" $LINENO
cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER1_NAME" --arg p "$RIDER1_PIN" '{name:$n,pin:$p}')"
if [ "$CV_HTTP_STATUS" = "200" ]; then
  cv_fail "expected unique name 1 to be unregistered before signup, identify returned 200: $CV_HTTP_BODY" $LINENO
fi
cv_prereq "second rider name is not registered yet (identify rejects it)" $LINENO
cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER2_NAME" --arg p "$RIDER2_PIN" '{name:$n,pin:$p}')"
if [ "$CV_HTTP_STATUS" = "200" ]; then
  cv_fail "expected unique name 2 to be unregistered before signup, identify returned 200: $CV_HTTP_BODY" $LINENO
fi

# When
cv_step When "two riders sign up one after the other with different unique names" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER1_NAME" --arg p "$RIDER1_PIN" '{name:$n,pin:$p}')"
SIGNUP1_STATUS="$CV_HTTP_STATUS"
SIGNUP1_BODY="$CV_HTTP_BODY"
cv_http POST /api/users/signup "$(jq -nc --arg n "$RIDER2_NAME" --arg p "$RIDER2_PIN" '{name:$n,pin:$p}')"
SIGNUP2_STATUS="$CV_HTTP_STATUS"
SIGNUP2_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "each signup succeeds and the two profiles have different user IDs" $LINENO
[ "$SIGNUP1_STATUS" = "201" ] || cv_fail "expected 201 Created from rider 1 signup, got $SIGNUP1_STATUS: $SIGNUP1_BODY" $LINENO
[ "$SIGNUP2_STATUS" = "201" ] || cv_fail "expected 201 Created from rider 2 signup, got $SIGNUP2_STATUS: $SIGNUP2_BODY" $LINENO

USER1_ID="$(printf '%s' "$SIGNUP1_BODY" | jq -r '.userId // empty')"
case "$USER1_ID" in ''|*[!0-9]*) cv_fail "expected numeric userId in rider 1 signup response, got '$USER1_ID'" $LINENO ;; esac
[ "$USER1_ID" -gt 0 ] || cv_fail "expected positive userId for rider 1, got $USER1_ID" $LINENO

USER2_ID="$(printf '%s' "$SIGNUP2_BODY" | jq -r '.userId // empty')"
case "$USER2_ID" in ''|*[!0-9]*) cv_fail "expected numeric userId in rider 2 signup response, got '$USER2_ID'" $LINENO ;; esac
[ "$USER2_ID" -gt 0 ] || cv_fail "expected positive userId for rider 2, got $USER2_ID" $LINENO

[ "$USER1_ID" != "$USER2_ID" ] || cv_fail "expected distinct user IDs, but both received $USER1_ID" $LINENO

USER1_NAME="$(printf '%s' "$SIGNUP1_BODY" | jq -r '.userName // empty')"
[ "$USER1_NAME" = "$RIDER1_NAME" ] || cv_fail "expected userName '$RIDER1_NAME', got '$USER1_NAME'" $LINENO

USER2_NAME="$(printf '%s' "$SIGNUP2_BODY" | jq -r '.userName // empty')"
[ "$USER2_NAME" = "$RIDER2_NAME" ] || cv_fail "expected userName '$RIDER2_NAME', got '$USER2_NAME'" $LINENO

# Both profiles can be identified by their credentials and resolve to their respective user IDs
cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER1_NAME" --arg p "$RIDER1_PIN" '{name:$n,pin:$p}')"
[ "$CV_HTTP_STATUS" = "200" ] || cv_fail "expected identify of rider 1 to return 200, got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO
ID1="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')"
[ "$ID1" = "$USER1_ID" ] || cv_fail "expected identify for rider 1 to return userId $USER1_ID, got '$ID1'" $LINENO

cv_http POST /api/users/identify "$(jq -nc --arg n "$RIDER2_NAME" --arg p "$RIDER2_PIN" '{name:$n,pin:$p}')"
[ "$CV_HTTP_STATUS" = "200" ] || cv_fail "expected identify of rider 2 to return 200, got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO
ID2="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')"
[ "$ID2" = "$USER2_ID" ] || cv_fail "expected identify for rider 2 to return userId $USER2_ID, got '$ID2'" $LINENO

# Cleanup
cv_step Cleanup "no user delete endpoint exists; riders use unique suffixed names" $LINENO
echo "left users $USER1_ID ($RIDER1_NAME) and $USER2_ID ($RIDER2_NAME) in place; no DELETE route for users"

echo "CODEVALID_TEST_ASSERTION_OK:api_59612528_2"
