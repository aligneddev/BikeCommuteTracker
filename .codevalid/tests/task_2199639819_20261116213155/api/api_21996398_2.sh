#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
WORK="$(mktemp -d)"
RIDER_NAME="exporter${SUFFIX}"
OTHER_RIDER_NAME="other${SUFFIX}"
PIN="4821"
NOTE_2024_1="r2024first-${SUFFIX}"
NOTE_2024_2="r2024second-${SUFFIX}"
NOTE_OTHER_2023="other2023-${SUFFIX}"

RIDE_IDS=()
OTHER_RIDE_IDS=()

signup() {
  local name="$1"
  cv_http POST /api/users/signup "$(jq -nc --arg n "$name" --arg p "$PIN" '{name:$n,pin:$p}')"
  if [ "$CV_HTTP_STATUS" != "201" ]; then
    cv_fail "expected 201 signing up $name got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO
  fi
  SIGNUP_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.userId')"
}

record_ride() {
  local uid="$1" dt="$2" miles="$3" note="$4"
  cv_http POST /api/rides \
    "$(jq -nc --arg d "$dt" --argjson m "$miles" --arg n "$note" \
      '{rideDateTimeLocal:$d,miles:$m,rideMinutes:30,note:$n,weatherUserOverridden:true}')" \
    -H "X-User-Id: $uid"
  if [ "$CV_HTTP_STATUS" != "201" ]; then
    cv_fail "expected 201 recording ride $dt got $CV_HTTP_STATUS: $CV_HTTP_BODY" $LINENO
  fi
  RIDE_ID="$(printf '%s' "$CV_HTTP_BODY" | jq -r '.rideId')"
}

# Given
cv_step Given "a rider has rides only in 2024 and another rider has a ride in 2023" $LINENO
cv_prereq "sign up rider and other rider" $LINENO
signup "$RIDER_NAME"; RIDER_ID="$SIGNUP_ID"
signup "$OTHER_RIDER_NAME"; OTHER_RIDER_ID="$SIGNUP_ID"
cv_prereq "record rider's rides in 2024" $LINENO
record_ride "$RIDER_ID" "2024-04-12T08:30:00" 6.0 "$NOTE_2024_1"; RIDE_IDS+=("$RIDE_ID")
record_ride "$RIDER_ID" "2024-10-05T17:15:00" 8.5 "$NOTE_2024_2"; RIDE_IDS+=("$RIDE_ID")
cv_prereq "record other rider's ride in 2023" $LINENO
record_ride "$OTHER_RIDER_ID" "2023-07-20T12:00:00" 4.0 "$NOTE_OTHER_2023"; OTHER_RIDE_IDS+=("$RIDE_ID")

# When
cv_step When "the rider exports their ride history" $LINENO
EXPORT_STATUS="$(curl -sS -H "X-User-Id: $RIDER_ID" -D "$WORK/headers.txt" -o "$WORK/export.zip" \
  -w '%{http_code}' "$BASE_URL/api/exports/rides" || echo 000)"
cv_http GET "$BASE_URL/api/exports/rides" "$EXPORT_STATUS"
echo "RESPONSE_HEADERS:"; cat "$WORK/headers.txt"
echo "ZIP size: $(wc -c < "$WORK/export.zip") bytes"
if [ "$EXPORT_STATUS" != "200" ]; then
  cv_fail "expected 200 from GET /api/exports/rides got $EXPORT_STATUS" $LINENO
fi

# Then
cv_step Then "the archive contains exactly one file 2024.csv and no files for years without rides" $LINENO
if ! grep -qi '^content-type: application/zip' "$WORK/headers.txt"; then
  cv_fail "expected Content-Type application/zip got $(grep -i '^content-type' "$WORK/headers.txt" || echo none)" $LINENO
fi
if ! unzip -tq "$WORK/export.zip" >/dev/null 2>&1; then
  cv_fail "expected a valid ZIP archive got an unreadable body" $LINENO
fi
ENTRIES="$(unzip -Z1 "$WORK/export.zip" | sort | tr '\n' ' ' | sed 's/ $//')"
echo "ZIP entries: $ENTRIES"
if [ "$ENTRIES" != "2024.csv" ]; then
  cv_fail "expected ZIP entries to be exactly '2024.csv' got '$ENTRIES'" $LINENO
fi
unzip -p "$WORK/export.zip" 2024.csv | tr -d '\r' | sed '1s/^\xEF\xBB\xBF//' > "$WORK/2024.csv"
echo "--- 2024.csv"; cat "$WORK/2024.csv"

if ! head -n1 "$WORK/2024.csv" | grep -q 'Date'; then
  cv_fail "expected 2024.csv to start with a header row got '$(head -n1 "$WORK/2024.csv")'" $LINENO
fi
bad="$(tail -n +2 "$WORK/2024.csv" | grep -v '^$' | grep -v "^\"\?2024-" || true)"
if [ -n "$bad" ]; then
  cv_fail "expected every row of 2024.csv to be a 2024 ride got '$bad'" $LINENO
fi

ROWS_2024="$(tail -n +2 "$WORK/2024.csv" | grep -c -v '^$' || true)"
[ "$ROWS_2024" = "2" ] || cv_fail "expected 2 data rows in 2024.csv got $ROWS_2024" $LINENO

grep -q "$NOTE_2024_1" "$WORK/2024.csv" || cv_fail "expected 2024.csv to contain ride note $NOTE_2024_1" $LINENO
grep -q "$NOTE_2024_2" "$WORK/2024.csv" || cv_fail "expected 2024.csv to contain ride note $NOTE_2024_2" $LINENO
if grep -q "$NOTE_OTHER_2023" "$WORK/2024.csv"; then
  cv_fail "expected no rides of other rider in export got note $NOTE_OTHER_2023" $LINENO
fi

# Cleanup
cv_step Cleanup "delete the rides created for both riders" $LINENO
for id in "${RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/$id" -H "X-User-Id: $RIDER_ID" || true
done
for id in "${OTHER_RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/$id" -H "X-User-Id: $OTHER_RIDER_ID" || true
done
rm -rf "$WORK"

echo "CODEVALID_TEST_ASSERTION_OK:api_21996398_2"
