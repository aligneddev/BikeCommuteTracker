#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
PIN="1234"

signup() {
  local name="$1"
  cv_http POST /api/users/signup "$(jq -nc --arg n "$name" --arg p "$PIN" '{name:$n,pin:$p}')"
  [ "$CV_HTTP_STATUS" = "201" ] || cv_fail "expected 201 from signup of $name got $CV_HTTP_STATUS" $LINENO
  SIGNUP_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')"
  [ -n "$SIGNUP_ID" ] || cv_fail "expected userId in signup response got none" $LINENO
}

add_expense() {
  cv_http POST /api/expenses -H "X-User-Id: $1" \
    -F "expenseDate=$2" -F "amount=$3" --form-string "notes=$4"
  [ "$CV_HTTP_STATUS" = "201" ] || cv_fail "expected 201 creating expense for user $1 got $CV_HTTP_STATUS" $LINENO
  LAST_EXPENSE_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenseId // empty')"
  [ -n "$LAST_EXPENSE_ID" ] || cv_fail "expected expenseId in create response got none" $LINENO
}

# Given
cv_step Given "A rider exists with an expense record" $LINENO
cv_prereq "Sign up rider" $LINENO
signup "Header Check Rider $SUFFIX"; RIDER_ID="$SIGNUP_ID"

cv_prereq "Create an expense for the rider" $LINENO
add_expense "$RIDER_ID" "2026-03-15" "42.50" "Helmet $SUFFIX"
EXPENSE_ID="$LAST_EXPENSE_ID"

# When
cv_step When "Rider triggers Export Expenses (GET /api/exports/expenses)" $LINENO
cv_http GET /api/exports/expenses -H "X-User-Id: $RIDER_ID"
EXPORT_STATUS="$CV_HTTP_STATUS"
EXPORT_HEADERS="$(cat "$CV_HTTP_HEADERS_FILE")"
EXPORT_BODY="$(cat "$CV_HTTP_BODY_FILE"; echo x)"; EXPORT_BODY="${EXPORT_BODY%x}"

# Then
cv_step Then "The file starts with a header row matching existing expense fields and introducing no new fields" $LINENO
[ "$EXPORT_STATUS" = "200" ] || cv_fail "expected 200 from export got $EXPORT_STATUS" $LINENO

CTYPE="$(printf '%s' "$EXPORT_HEADERS" | grep -i '^content-type:' | tr -d '\r' || true)"
printf '%s' "$CTYPE" | grep -qi 'text/csv' || cv_fail "expected Content-Type text/csv got '$CTYPE'" $LINENO

BODY_NOCR="$(printf '%s' "$EXPORT_BODY" | tr -d '\r')"
HEADER_LINE="$(printf '%s\n' "$BODY_NOCR" | head -n1 | sed 's/^\xEF\xBB\xBF//')"

[ -n "$HEADER_LINE" ] || cv_fail "expected non-empty header row in CSV export" $LINENO
[ "$HEADER_LINE" = "Date,Amount,Notes,CreatedAtUtc" ] || cv_fail "expected header 'Date,Amount,Notes,CreatedAtUtc' got '$HEADER_LINE'" $LINENO

IFS=',' read -r -a COLUMNS <<< "$HEADER_LINE"
[ "${#COLUMNS[@]}" -eq 4 ] || cv_fail "expected exactly 4 columns got ${#COLUMNS[@]}" $LINENO

for col in "${COLUMNS[@]}"; do
  case "$col" in
    Date|Amount|Notes|CreatedAtUtc)
      ;;
    *)
      cv_fail "unexpected column '$col' in CSV export header; introduces an unknown field" $LINENO
      ;;
  esac
done

DATA_LINE="$(printf '%s\n' "$BODY_NOCR" | tail -n +2 | grep -v '^$' | head -n1 || true)"
[ -n "$DATA_LINE" ] || cv_fail "expected at least one data row following the header" $LINENO

# Cleanup
cv_step Cleanup "Delete the created expense" $LINENO
cv_http DELETE "/api/expenses/$EXPENSE_ID" -H "X-User-Id: $RIDER_ID" || true

echo "CODEVALID_TEST_ASSERTION_OK:api_90261569_2"
