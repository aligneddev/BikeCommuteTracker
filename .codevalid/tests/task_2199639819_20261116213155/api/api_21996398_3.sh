#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
WORK="$(mktemp -d)"
RIDER_NAME="norides${SUFFIX}"
OTHER_RIDER_NAME="other${SUFFIX}"
PIN="4821"
OTHER_NOTE="othernote-${SUFFIX}"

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
cv_step Given "a rider exists with no recorded rides, and another rider exists with rides" $LINENO
cv_prereq "sign up rider with no rides and other rider" $LINENO
signup "$RIDER_NAME"; RIDER_ID="$SIGNUP_ID"
signup "$OTHER_RIDER_NAME"; OTHER_RIDER_ID="$SIGNUP_ID"
cv_prereq "record a ride for other rider" $LINENO
record_ride "$OTHER_RIDER_ID" "2024-05-10T09:00:00" 5.0 "$OTHER_NOTE"; OTHER_RIDE_IDS+=("$RIDE_ID")

# When
cv_step When "the rider with no rides requests their ride history export" $LINENO
EXPORT_STATUS="$(curl -sS -H "X-User-Id: $RIDER_ID" -D "$WORK/headers.txt" -o "$WORK/export.zip" \
  -w '%{http_code}' "$BASE_URL/api/exports/rides" || echo 000)"
cv_http GET "$BASE_URL/api/exports/rides" "$EXPORT_STATUS"
echo "RESPONSE_HEADERS:"; cat "$WORK/headers.txt"
echo "ZIP size: $(wc -c < "$WORK/export.zip") bytes"
if [ "$EXPORT_STATUS" != "200" ]; then
  cv_fail "expected 200 from GET /api/exports/rides got $EXPORT_STATUS" $LINENO
fi

# Then
cv_step Then "the archive contains a single CSV with only the header row and no data rows" $LINENO
if ! grep -qi '^content-type: application/zip' "$WORK/headers.txt"; then
  cv_fail "expected Content-Type application/zip got $(grep -i '^content-type' "$WORK/headers.txt" || echo none)" $LINENO
fi
if ! unzip -tq "$WORK/export.zip" >/dev/null 2>&1; then
  cv_fail "expected a valid ZIP archive got an unreadable body" $LINENO
fi
ENTRIES="$(unzip -Z1 "$WORK/export.zip" | tr '\n' ' ' | sed 's/ $//')"
echo "ZIP entries: $ENTRIES"
ENTRY_COUNT="$(unzip -Z1 "$WORK/export.zip" | grep -v '^$' | wc -l)"
if [ "$ENTRY_COUNT" -ne 1 ]; then
  cv_fail "expected exactly 1 file in the ZIP archive got $ENTRY_COUNT ('$ENTRIES')" $LINENO
fi
CSV_FILE="$(unzip -Z1 "$WORK/export.zip" | head -n1)"
case "$CSV_FILE" in
  *.csv) ;;
  *) cv_fail "expected file in ZIP to be a CSV file got '$CSV_FILE'" $LINENO ;;
esac

unzip -p "$WORK/export.zip" "$CSV_FILE" | tr -d '\r' | sed '1s/^\xEF\xBB\xBF//' > "$WORK/single.csv"
echo "--- $CSV_FILE content:"; cat "$WORK/single.csv"

# Header row check
FIRST_LINE="$(head -n1 "$WORK/single.csv")"
if ! printf '%s' "$FIRST_LINE" | grep -q 'Date'; then
  cv_fail "expected CSV to start with a header row containing Date got '$FIRST_LINE'" $LINENO
fi

# No data rows check
DATA_ROWS="$(tail -n +2 "$WORK/single.csv" | grep -c -v '^$' || true)"
if [ "$DATA_ROWS" -ne 0 ]; then
  cv_fail "expected 0 data rows in header-only CSV got $DATA_ROWS data rows" $LINENO
fi

# Total non-empty lines in CSV must be exactly 1 (the header)
TOTAL_LINES="$(grep -c -v '^$' "$WORK/single.csv" || true)"
if [ "$TOTAL_LINES" -ne 1 ]; then
  cv_fail "expected exactly 1 non-empty line (header) in CSV got $TOTAL_LINES" $LINENO
fi

# Ensure other rider's data did not leak
if grep -q "$OTHER_NOTE" "$WORK/single.csv"; then
  cv_fail "expected no rides of other rider in export got note $OTHER_NOTE" $LINENO
fi

# Cleanup
cv_step Cleanup "delete the rides created for other rider" $LINENO
for id in "${OTHER_RIDE_IDS[@]}"; do
  cv_http DELETE "/api/rides/$id" -H "X-User-Id: $OTHER_RIDER_ID" || true
done
rm -rf "$WORK"

echo "CODEVALID_TEST_ASSERTION_OK:api_21996398_3"
