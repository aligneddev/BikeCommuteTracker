#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
WORK="$(mktemp -d)"
RIDER_NAME="rider4_${SUFFIX}"
OTHER_RIDER_NAME="other4_${SUFFIX}"
PIN="4821"

NOTE_2023_1="r23_1_${SUFFIX}"
NOTE_2023_2="r23_2_${SUFFIX}"
NOTE_2024_1="r24_1_${SUFFIX}"
NOTE_2024_2="r24_2_${SUFFIX}"
NOTE_2024_3="r24_3_${SUFFIX}"
NOTE_2025_1="r25_1_${SUFFIX}"

OTHER_NOTE="other_r_${SUFFIX}"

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
cv_step Given "a rider has rides across multiple years (2 in 2023, 3 in 2024, 1 in 2025) and another rider has a ride" $LINENO
cv_prereq "sign up rider and other rider" $LINENO
signup "$RIDER_NAME"; RIDER_ID="$SIGNUP_ID"
signup "$OTHER_RIDER_NAME"; OTHER_RIDER_ID="$SIGNUP_ID"

cv_prereq "record rider's 6 rides across 2023, 2024, and 2025" $LINENO
record_ride "$RIDER_ID" "2023-04-10T08:00:00" 5.0 "$NOTE_2023_1"; RIDE_IDS+=("$RIDE_ID")
record_ride "$RIDER_ID" "2023-09-15T17:30:00" 6.5 "$NOTE_2023_2"; RIDE_IDS+=("$RIDE_ID")
record_ride "$RIDER_ID" "2024-02-01T08:15:00" 7.0 "$NOTE_2024_1"; RIDE_IDS+=("$RIDE_ID")
record_ride "$RIDER_ID" "2024-06-20T12:00:00" 12.0 "$NOTE_2024_2"; RIDE_IDS+=("$RIDE_ID")
record_ride "$RIDER_ID" "2024-11-10T16:45:00" 4.5 "$NOTE_2024_3"; RIDE_IDS+=("$RIDE_ID")
record_ride "$RIDER_ID" "2025-05-05T07:20:00" 15.0 "$NOTE_2025_1"; RIDE_IDS+=("$RIDE_ID")

cv_prereq "record other rider's ride" $LINENO
record_ride "$OTHER_RIDER_ID" "2024-08-08T08:00:00" 8.0 "$OTHER_NOTE"; OTHER_RIDE_IDS+=("$RIDE_ID")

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
cv_step Then "each per-year CSV contains exactly one row per ride from that year with no summary rows" $LINENO
if ! grep -qi '^content-type: application/zip' "$WORK/headers.txt"; then
  cv_fail "expected Content-Type application/zip got $(grep -i '^content-type' "$WORK/headers.txt" || echo none)" $LINENO
fi
if ! unzip -tq "$WORK/export.zip" >/dev/null 2>&1; then
  cv_fail "expected a valid ZIP archive got an unreadable body" $LINENO
fi

ENTRIES="$(unzip -Z1 "$WORK/export.zip" | sort | tr '\n' ' ' | sed 's/ $//')"
echo "ZIP entries: $ENTRIES"
if [ "$ENTRIES" != "2023.csv 2024.csv 2025.csv" ]; then
  cv_fail "expected ZIP entries '2023.csv 2024.csv 2025.csv' got '$ENTRIES'" $LINENO
fi

TOTAL_DATA_ROWS=0
ALL_NOTES=("$NOTE_2023_1" "$NOTE_2023_2" "$NOTE_2024_1" "$NOTE_2024_2" "$NOTE_2024_3" "$NOTE_2025_1")

# Extract and verify each year's CSV
for y in 2023 2024 2025; do
  unzip -p "$WORK/export.zip" "$y.csv" | tr -d '\r' | sed '1s/^\xEF\xBB\xBF//' > "$WORK/$y.csv"
  echo "--- $y.csv content:"
  cat "$WORK/$y.csv"

  # Verify header row
  FIRST_LINE="$(head -n1 "$WORK/$y.csv")"
  if ! printf '%s' "$FIRST_LINE" | grep -q 'Date'; then
    cv_fail "expected $y.csv header row to contain 'Date' got '$FIRST_LINE'" $LINENO
  fi

  # Verify every non-empty row after header starts with the year
  bad="$(tail -n +2 "$WORK/$y.csv" | grep -v '^$' | grep -v "^\"\?$y-" || true)"
  if [ -n "$bad" ]; then
    cv_fail "expected every data row of $y.csv to be a $y ride got '$bad'" $LINENO
  fi

  # Check that summary/total indicators do not exist in rows
  for keyword in "Total" "TOTAL" "Subtotal" "SUBTOTAL" "Summary" "SUMMARY" "Average" "AVERAGE"; do
    if tail -n +2 "$WORK/$y.csv" | grep -qi "^\"*${keyword}"; then
      cv_fail "found summary row starting with '$keyword' in $y.csv" $LINENO
    fi
  done

  # Verify row counts per year
  COUNT="$(tail -n +2 "$WORK/$y.csv" | grep -c -v '^$' || true)"
  case "$y" in
    2023) EXPECTED=2 ;;
    2024) EXPECTED=3 ;;
    2025) EXPECTED=1 ;;
  esac
  if [ "$COUNT" -ne "$EXPECTED" ]; then
    cv_fail "expected $EXPECTED data rows in $y.csv got $COUNT" $LINENO
  fi

  TOTAL_DATA_ROWS=$((TOTAL_DATA_ROWS + COUNT))
done

# Verify total data rows across all CSVs equals the rider's total ride count (6)
if [ "$TOTAL_DATA_ROWS" -ne 6 ]; then
  cv_fail "expected 6 total data rows across all CSVs got $TOTAL_DATA_ROWS" $LINENO
fi

# Verify every single ride appears exactly once across all CSVs (none omitted, none duplicated)
for note in "${ALL_NOTES[@]}"; do
  occurrences=0
  for y in 2023 2024 2025; do
    if grep -q "$note" "$WORK/$y.csv"; then
      occurrences=$((occurrences + 1))
    fi
  done
  if [ "$occurrences" -eq 0 ]; then
    cv_fail "ride with note '$note' was omitted from export" $LINENO
  elif [ "$occurrences" -gt 1 ]; then
    cv_fail "ride with note '$note' was duplicated in export ($occurrences occurrences)" $LINENO
  fi
done

# Verify specific rides are in their own year's file
grep -q "$NOTE_2023_1" "$WORK/2023.csv" || cv_fail "expected $NOTE_2023_1 in 2023.csv" $LINENO
grep -q "$NOTE_2023_2" "$WORK/2023.csv" || cv_fail "expected $NOTE_2023_2 in 2023.csv" $LINENO
grep -q "$NOTE_2024_1" "$WORK/2024.csv" || cv_fail "expected $NOTE_2024_1 in 2024.csv" $LINENO
grep -q "$NOTE_2024_2" "$WORK/2024.csv" || cv_fail "expected $NOTE_2024_2 in 2024.csv" $LINENO
grep -q "$NOTE_2024_3" "$WORK/2024.csv" || cv_fail "expected $NOTE_2024_3 in 2024.csv" $LINENO
grep -q "$NOTE_2025_1" "$WORK/2025.csv" || cv_fail "expected $NOTE_2025_1 in 2025.csv" $LINENO

# Verify other rider's ride does not appear anywhere
if cat "$WORK/2023.csv" "$WORK/2024.csv" "$WORK/2025.csv" | grep -q "$OTHER_NOTE"; then
  cv_fail "expected other rider's ride not to appear in export got note $OTHER_NOTE" $LINENO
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

echo "CODEVALID_TEST_ASSERTION_OK:api_21996398_4"
