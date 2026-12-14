#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
VALID_PIN="482913"

# Given
cv_step Given "API is healthy and a valid PIN is prepared" $LINENO
cv_prereq "API healthy" $LINENO
cv_http GET /health 200

# When
cv_step When "POST /api/users/signup is called with an empty name and then with a whitespace-only name" $LINENO
cv_http POST /api/users/signup "$(jq -nc --arg p "$VALID_PIN" '{name:"",pin:$p}')"
EMPTY_STATUS="$CV_HTTP_STATUS"
EMPTY_BODY="$CV_HTTP_BODY"

cv_http POST /api/users/signup "$(jq -nc --arg p "$VALID_PIN" '{name:"   ",pin:$p}')"
SPACES_STATUS="$CV_HTTP_STATUS"
SPACES_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "both requests are rejected with a name field error and no user is created" $LINENO
[ "$EMPTY_STATUS" = "400" ] || cv_fail "expected 400 Bad Request for empty name, got $EMPTY_STATUS: $EMPTY_BODY" $LINENO
[ "$SPACES_STATUS" = "400" ] || cv_fail "expected 400 Bad Request for whitespace name, got $SPACES_STATUS: $SPACES_BODY" $LINENO

EMPTY_CODE="$(printf '%s' "$EMPTY_BODY" | jq -r '.code // empty')"
[ "$EMPTY_CODE" = "validation_failed" ] || cv_fail "expected code 'validation_failed' for empty name, got '$EMPTY_CODE'" $LINENO

SPACES_CODE="$(printf '%s' "$SPACES_BODY" | jq -r '.code // empty')"
[ "$SPACES_CODE" = "validation_failed" ] || cv_fail "expected code 'validation_failed' for whitespace name, got '$SPACES_CODE'" $LINENO

if ! printf '%s' "$EMPTY_BODY" | jq -e '.details[] | select(. == "Name is required.")' >/dev/null 2>&1; then
  cv_fail "expected 'Name is required.' in details for empty name, got $EMPTY_BODY" $LINENO
fi

if ! printf '%s' "$SPACES_BODY" | jq -e '.details[] | select(. == "Name is required.")' >/dev/null 2>&1; then
  cv_fail "expected 'Name is required.' in details for whitespace-only name, got $SPACES_BODY" $LINENO
fi

if printf '%s' "$EMPTY_BODY" | jq -e '.userId' >/dev/null 2>&1; then
  cv_fail "expected no userId returned for empty name signup, got $EMPTY_BODY" $LINENO
fi

if printf '%s' "$SPACES_BODY" | jq -e '.userId' >/dev/null 2>&1; then
  cv_fail "expected no userId returned for whitespace name signup, got $SPACES_BODY" $LINENO
fi

# Cleanup
cv_step Cleanup "no user created; nothing to remove" $LINENO

echo "CODEVALID_TEST_ASSERTION_OK:api_59612528_4"
