#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Replace with Import updates the existing expense through a new edit event,
# replacing its date and amount with the imported values.
# Endpoints: POST /api/users/signup, POST /api/expenses, POST /api/expense-imports/preview,
#            POST /api/expense-imports/{jobId}/confirm, GET /api/expenses,
#            DELETE /api/expense-imports/{jobId}, DELETE /api/expenses/{id}
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="repimp_${SUFFIX}"
RIDER_PIN="4321"
CSV_FILE="${TMPDIR:-/tmp}/expense_replace_${SUFFIX}.csv"
EXISTING_NOTE="Original expense note ${SUFFIX}"
INCOMING_NOTE="Replaced expense note ${SUFFIX}"
JOB_ID=""
EXISTING_ID=""
USER_ID=""

num_eq() { jq -n --arg a "$1" --arg b "$2" '($a|tonumber) == ($b|tonumber)' | grep -q true; }

# Given
cv_step Given "rider with saved expense and a previewed CSV duplicate row" $LINENO
cv_prereq "sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 201
USER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')"
[ -n "$USER_ID" ] || cv_fail "expected userId in signup response got: $CV_HTTP_BODY" $LINENO
AUTH=(-H "X-User-Id: ${USER_ID}")

cv_prereq "record saved expense 2024-03-10 25.00" $LINENO
cv_http POST /api/expenses 201 "${AUTH[@]}" \
  -F "expenseDate=2024-03-10" -F "amount=25.00" -F "notes=${EXISTING_NOTE}"
EXISTING_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenseId // empty')"
[ -n "$EXISTING_ID" ] || cv_fail "expected expenseId from POST /api/expenses got: $CV_HTTP_BODY" $LINENO

cv_http GET /api/expenses 200 "${AUTH[@]}"
BEFORE="$(printf '%s' "$CV_HTTP_BODY" | jq -c --argjson id "$EXISTING_ID" '.expenses[] | select(.expenseId == $id)')"
[ -n "$BEFORE" ] || cv_fail "expected saved expense $EXISTING_ID in history got: $CV_HTTP_BODY" $LINENO
BEFORE_VERSION="$(printf '%s' "$BEFORE" | jq -r '.version')"

printf 'Date,Amount,Note\n2024-03-10,25.00,%s\n' "$INCOMING_NOTE" > "$CSV_FILE"

cv_prereq "preview CSV with duplicate row" $LINENO
cv_http POST /api/expense-imports/preview 200 "${AUTH[@]}" -F "file=@${CSV_FILE};filename=replace_${SUFFIX}.csv;type=text/csv"
JOB_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.jobId // empty')"
[ -n "$JOB_ID" ] || cv_fail "expected jobId from preview got: $CV_HTTP_BODY" $LINENO
DUP_ROW="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.duplicates[0].rowNumber // empty')"
DUP_N="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.duplicates | length')"
[ "$DUP_N" = "1" ] && [ "$DUP_ROW" = "1" ] || cv_fail "expected one duplicate at row 1 in preview got: $CV_HTTP_BODY" $LINENO

# When
cv_step When "confirm the import choosing Replace with Import for the duplicate row" $LINENO
cv_http POST "/api/expense-imports/${JOB_ID}/confirm" \
  "{\"overrideAllDuplicates\":false,\"duplicateChoices\":[{\"rowNumber\":${DUP_ROW},\"resolution\":\"replace-with-import\"}]}" \
  -H "X-User-Id: ${USER_ID}"
CONFIRM_STATUS="$CV_HTTP_STATUS"
CONFIRM_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "existing expense carries the imported values through a new edit event and total expense count is unchanged" $LINENO
[ "$CONFIRM_STATUS" = "200" ] || cv_fail "expected 200 from confirm got $CONFIRM_STATUS: $CONFIRM_BODY" $LINENO
IMPORTED="$(printf '%s' "$CONFIRM_BODY" | jq -r '.importedRows')"
SKIPPED="$(printf '%s' "$CONFIRM_BODY" | jq -r '.skippedRows')"
FAILED="$(printf '%s' "$CONFIRM_BODY" | jq -r '.failedRows')"
[ "$IMPORTED" = "1" ] || cv_fail "expected importedRows 1 got $IMPORTED" $LINENO
[ "$SKIPPED" = "0" ] || cv_fail "expected skippedRows 0 got $SKIPPED" $LINENO
[ "$FAILED" = "0" ] || cv_fail "expected failedRows 0 got $FAILED" $LINENO

cv_http GET /api/expenses 200 "${AUTH[@]}"
HIST="$CV_HTTP_BODY"
CNT="$(printf '%s' "$HIST" | jq -r '.expenseCount')"
[ "$CNT" = "1" ] || cv_fail "expected expense count to remain 1 got $CNT" $LINENO

AFTER="$(printf '%s' "$HIST" | jq -c --argjson id "$EXISTING_ID" '.expenses[] | select(.expenseId == $id)')"
[ -n "$AFTER" ] || cv_fail "expected existing expense $EXISTING_ID to still be present" $LINENO

case "$(printf '%s' "$AFTER" | jq -r '.expenseDate')" in 2024-03-10*) ;; *) cv_fail "expected expenseDate 2024-03-10 got $(printf '%s' "$AFTER" | jq -r '.expenseDate')" $LINENO ;; esac
num_eq "$(printf '%s' "$AFTER" | jq -r '.amount')" 25 || cv_fail "expected amount 25.00 got $(printf '%s' "$AFTER" | jq -r '.amount')" $LINENO
[ "$(printf '%s' "$AFTER" | jq -r '.notes')" = "$INCOMING_NOTE" ] || cv_fail "expected updated note '$INCOMING_NOTE' got $(printf '%s' "$AFTER" | jq -r '.notes')" $LINENO

AFTER_VERSION="$(printf '%s' "$AFTER" | jq -r '.version')"
EXPECTED_VERSION=$((BEFORE_VERSION + 1))
[ "$AFTER_VERSION" = "$EXPECTED_VERSION" ] || cv_fail "expected version $EXPECTED_VERSION (new edit event) got $AFTER_VERSION" $LINENO

# Cleanup
cv_step Cleanup "delete import job and saved expense" $LINENO
if [ -n "$JOB_ID" ]; then cv_http DELETE "/api/expense-imports/${JOB_ID}" "${AUTH[@]}"; fi
cv_http GET /api/expenses "${AUTH[@]}"
for id in $(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenses[]?.expenseId' 2>/dev/null || true); do
  cv_http DELETE "/api/expenses/${id}" "${AUTH[@]}"
done
rm -f "$CSV_FILE"

echo "CODEVALID_TEST_ASSERTION_OK:api_77507982_7"
