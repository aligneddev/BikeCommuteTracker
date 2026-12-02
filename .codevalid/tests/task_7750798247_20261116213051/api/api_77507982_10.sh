#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

# Choosing "Override All Duplicates" before confirming bypasses all duplicate checks
# and imports every valid row as a new expense alongside existing ones, without replacing or merging.
# Endpoints: POST /api/users/signup, POST /api/expenses, POST /api/expense-imports/preview,
#            POST /api/expense-imports/{jobId}/confirm, GET /api/expenses,
#            DELETE /api/expense-imports/{jobId}, DELETE /api/expenses/{id}
BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="ovrdall_${SUFFIX}"
RIDER_PIN="4321"
CSV_FILE="${TMPDIR:-/tmp}/expense_override_${SUFFIX}.csv"
EXISTING_NOTE_1="Saved expense 1 ${SUFFIX}"
EXISTING_NOTE_2="Saved expense 2 ${SUFFIX}"
INCOMING_NOTE_1="CSV duplicate 1 ${SUFFIX}"
INCOMING_NOTE_2="CSV duplicate 2 ${SUFFIX}"
INCOMING_NOTE_3="CSV new row 3 ${SUFFIX}"
JOB_ID=""
EXISTING_ID_1=""
EXISTING_ID_2=""
USER_ID=""

num_eq() { jq -n --arg a "$1" --arg b "$2" '($a|tonumber) == ($b|tonumber)' | grep -q true; }

# Given
cv_step Given "rider with saved expenses and a previewed CSV containing duplicate rows" $LINENO
cv_prereq "sign up rider ${RIDER_NAME}" $LINENO
cv_http POST /api/users/signup "{\"name\":\"${RIDER_NAME}\",\"pin\":\"${RIDER_PIN}\"}" 201
USER_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId // empty')"
[ -n "$USER_ID" ] || cv_fail "expected userId in signup response got: $CV_HTTP_BODY" $LINENO
AUTH=(-H "X-User-Id: ${USER_ID}")

cv_prereq "record saved expense 1 2024-03-10 25.00" $LINENO
cv_http POST /api/expenses 201 "${AUTH[@]}" \
  -F "expenseDate=2024-03-10" -F "amount=25.00" -F "notes=${EXISTING_NOTE_1}"
EXISTING_ID_1="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenseId // empty')"
[ -n "$EXISTING_ID_1" ] || cv_fail "expected expenseId from POST /api/expenses got: $CV_HTTP_BODY" $LINENO

cv_prereq "record saved expense 2 2024-04-15 50.00" $LINENO
cv_http POST /api/expenses 201 "${AUTH[@]}" \
  -F "expenseDate=2024-04-15" -F "amount=50.00" -F "notes=${EXISTING_NOTE_2}"
EXISTING_ID_2="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenseId // empty')"
[ -n "$EXISTING_ID_2" ] || cv_fail "expected expenseId from POST /api/expenses got: $CV_HTTP_BODY" $LINENO

cv_http GET /api/expenses 200 "${AUTH[@]}"
BEFORE_1="$(printf '%s' "$CV_HTTP_BODY" | jq -c --argjson id "$EXISTING_ID_1" '.expenses[] | select(.expenseId == $id)')"
[ -n "$BEFORE_1" ] || cv_fail "expected saved expense 1 in history" $LINENO
BEFORE_V1="$(printf '%s' "$BEFORE_1" | jq -r '.version')"

BEFORE_2="$(printf '%s' "$CV_HTTP_BODY" | jq -c --argjson id "$EXISTING_ID_2" '.expenses[] | select(.expenseId == $id)')"
[ -n "$BEFORE_2" ] || cv_fail "expected saved expense 2 in history" $LINENO
BEFORE_V2="$(printf '%s' "$BEFORE_2" | jq -r '.version')"

printf 'Date,Amount,Note\n2024-03-10,25.00,%s\n2024-04-15,50.00,%s\n2024-05-20,15.00,%s\n' \
  "$INCOMING_NOTE_1" "$INCOMING_NOTE_2" "$INCOMING_NOTE_3" > "$CSV_FILE"

cv_prereq "preview CSV containing duplicate rows" $LINENO
cv_http POST /api/expense-imports/preview 200 "${AUTH[@]}" -F "file=@${CSV_FILE};filename=override_${SUFFIX}.csv;type=text/csv"
JOB_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.jobId // empty')"
[ -n "$JOB_ID" ] || cv_fail "expected jobId from preview got: $CV_HTTP_BODY" $LINENO
DUP_COUNT="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.duplicateCount')"
[ "$DUP_COUNT" = "2" ] || cv_fail "expected 2 duplicates in preview got $DUP_COUNT" $LINENO

# When
cv_step When "confirm the import choosing Override All Duplicates" $LINENO
cv_http POST "/api/expense-imports/${JOB_ID}/confirm" \
  '{"overrideAllDuplicates":true,"duplicateChoices":[]}' \
  -H "X-User-Id: ${USER_ID}"
CONFIRM_STATUS="$CV_HTTP_STATUS"
CONFIRM_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "all valid rows are imported as new expenses and existing matching expenses remain unchanged" $LINENO
[ "$CONFIRM_STATUS" = "200" ] || cv_fail "expected 200 from confirm got $CONFIRM_STATUS: $CONFIRM_BODY" $LINENO
IMPORTED="$(printf '%s' "$CONFIRM_BODY" | jq -r '.importedRows')"
SKIPPED="$(printf '%s' "$CONFIRM_BODY" | jq -r '.skippedRows')"
FAILED="$(printf '%s' "$CONFIRM_BODY" | jq -r '.failedRows')"
[ "$IMPORTED" = "3" ] || cv_fail "expected importedRows 3 got $IMPORTED" $LINENO
[ "$SKIPPED" = "0" ] || cv_fail "expected skippedRows 0 got $SKIPPED" $LINENO
[ "$FAILED" = "0" ] || cv_fail "expected failedRows 0 got $FAILED" $LINENO

cv_http GET /api/expenses 200 "${AUTH[@]}"
HIST="$CV_HTTP_BODY"
CNT="$(printf '%s' "$HIST" | jq -r '.expenseCount')"
[ "$CNT" = "5" ] || cv_fail "expected 5 total expenses (2 existing + 3 imported) got $CNT" $LINENO

# Verify existing matching expenses are unchanged
EX1="$(printf '%s' "$HIST" | jq -c --argjson id "$EXISTING_ID_1" '.expenses[] | select(.expenseId == $id)')"
[ -n "$EX1" ] || cv_fail "expected existing expense 1 to still exist" $LINENO
num_eq "$(printf '%s' "$EX1" | jq -r '.amount')" 25 || cv_fail "expected existing expense 1 amount 25.00 unchanged" $LINENO
[ "$(printf '%s' "$EX1" | jq -r '.notes')" = "$EXISTING_NOTE_1" ] || cv_fail "expected existing expense 1 note unchanged" $LINENO
[ "$(printf '%s' "$EX1" | jq -r '.version')" = "$BEFORE_V1" ] || cv_fail "expected existing expense 1 version unchanged" $LINENO
case "$(printf '%s' "$EX1" | jq -r '.expenseDate')" in 2024-03-10*) ;; *) cv_fail "expected existing expense 1 date 2024-03-10 unchanged" $LINENO ;; esac

EX2="$(printf '%s' "$HIST" | jq -c --argjson id "$EXISTING_ID_2" '.expenses[] | select(.expenseId == $id)')"
[ -n "$EX2" ] || cv_fail "expected existing expense 2 to still exist" $LINENO
num_eq "$(printf '%s' "$EX2" | jq -r '.amount')" 50 || cv_fail "expected existing expense 2 amount 50.00 unchanged" $LINENO
[ "$(printf '%s' "$EX2" | jq -r '.notes')" = "$EXISTING_NOTE_2" ] || cv_fail "expected existing expense 2 note unchanged" $LINENO
[ "$(printf '%s' "$EX2" | jq -r '.version')" = "$BEFORE_V2" ] || cv_fail "expected existing expense 2 version unchanged" $LINENO
case "$(printf '%s' "$EX2" | jq -r '.expenseDate')" in 2024-04-15*) ;; *) cv_fail "expected existing expense 2 date 2024-04-15 unchanged" $LINENO ;; esac

# Verify new expenses created alongside existing ones
NEW1="$(printf '%s' "$HIST" | jq -c --argjson id "$EXISTING_ID_1" --arg note "$INCOMING_NOTE_1" '[.expenses[] | select(.expenseId != $id and (.expenseDate | startswith("2024-03-10")) and .amount == 25 and .notes == $note)]')"
[ "$(printf '%s' "$NEW1" | jq 'length')" = "1" ] || cv_fail "expected new expense on 2024-03-10 with imported note got: $NEW1" $LINENO

NEW2="$(printf '%s' "$HIST" | jq -c --argjson id "$EXISTING_ID_2" --arg note "$INCOMING_NOTE_2" '[.expenses[] | select(.expenseId != $id and (.expenseDate | startswith("2024-04-15")) and .amount == 50 and .notes == $note)]')"
[ "$(printf '%s' "$NEW2" | jq 'length')" = "1" ] || cv_fail "expected new expense on 2024-04-15 with imported note got: $NEW2" $LINENO

NEW3="$(printf '%s' "$HIST" | jq -c --arg note "$INCOMING_NOTE_3" '[.expenses[] | select((.expenseDate | startswith("2024-05-20")) and .amount == 15 and .notes == $note)]')"
[ "$(printf '%s' "$NEW3" | jq 'length')" = "1" ] || cv_fail "expected new expense on 2024-05-20 with imported note got: $NEW3" $LINENO

# Cleanup
cv_step Cleanup "delete import job and all created expenses" $LINENO
if [ -n "$JOB_ID" ]; then cv_http DELETE "/api/expense-imports/${JOB_ID}" "${AUTH[@]}"; fi
cv_http GET /api/expenses "${AUTH[@]}"
for id in $(printf '%s' "$CV_HTTP_BODY" | jq -r '.expenses[]?.expenseId' 2>/dev/null || true); do
  cv_http DELETE "/api/expenses/${id}" "${AUTH[@]}"
done
rm -f "$CSV_FILE"

echo "CODEVALID_TEST_ASSERTION_OK:api_77507982_10"
