#!/usr/bin/env bash
set -euo pipefail
source "${CODEVALID_ROOT:-.}/.codevalid/lib/cv.sh"

BASE_URL="${BASE_URL:-http://app:6713}"
SUFFIX="$(date +%s%N)"
RIDER_NAME="cvprog${SUFFIX: -10}"
RIDER_PIN="5742"
CASE_ID="api_85162628_3"
ROW_COUNT=12
RS=$'\x1e'
SSE_FILE="${TMPDIR:-/tmp}/cv_sse_${CASE_ID}_${SUFFIX}.log"
SSE_ERR="${TMPDIR:-/tmp}/cv_sse_${CASE_ID}_${SUFFIX}.err"
SSE_PID=""

auth() { printf 'X-User-Id: %s' "$RIDER_ID"; }

cleanup_sse() {
  if [ -n "$SSE_PID" ] && kill -0 "$SSE_PID" 2>/dev/null; then
    kill "$SSE_PID" 2>/dev/null || true
    wait "$SSE_PID" 2>/dev/null || true
  fi
  SSE_PID=""
  rm -f "$SSE_FILE" "$SSE_ERR"
}
trap cleanup_sse EXIT

sse_frames_json() {
  if [ ! -f "$SSE_FILE" ]; then
    printf '[]'
    return 0
  fi
  sed -n 's/^data: //p' "$SSE_FILE" \
    | tr -d '\r' \
    | tr '\036' '\n' \
    | sed '/^$/d' \
    | jq -s '.' 2>/dev/null || printf '[]'
}

# Given
cv_step Given "a rider with a 12-row CSV import preview and an active real-time SignalR subscription" $LINENO
cv_prereq "sign up rider $RIDER_NAME" $LINENO
cv_http POST /api/users/signup "{\"name\":\"$RIDER_NAME\",\"pin\":\"$RIDER_PIN\"}" 201
RIDER_ID=$(jq -r '.userId // empty' <<<"$CV_HTTP_BODY")
[ -n "$RIDER_ID" ] || cv_fail "expected userId from signup got $CV_HTTP_BODY" $LINENO

CSV="Date,Miles,Time,Temp,Tags,Notes"
for i in $(seq 1 "$ROW_COUNT"); do
  CSV+=$'\n'"2024-03-03,5.0,$(( 20 + i )),60,commute,progress row $i $SUFFIX"
done
CSV_B64=$(printf '%s' "$CSV" | base64 | tr -d '\n')

cv_prereq "preview CSV import with $ROW_COUNT valid rows" $LINENO
cv_http POST /api/imports/preview "{\"fileName\":\"rides-$SUFFIX.csv\",\"contentBase64\":\"$CSV_B64\"}" 200 -H "$(auth)"
JOB_ID=$(jq -r '.importJobId // empty' <<<"$CV_HTTP_BODY")
VALID_ROWS=$(jq -r '.validRows // empty' <<<"$CV_HTTP_BODY")
[ -n "$JOB_ID" ] || cv_fail "expected importJobId from preview got $CV_HTTP_BODY" $LINENO
[ "$VALID_ROWS" = "$ROW_COUNT" ] || cv_fail "expected $ROW_COUNT valid rows in preview got $VALID_ROWS ($CV_HTTP_BODY)" $LINENO

cv_prereq "negotiate SignalR connection on /hubs/import-progress" $LINENO
cv_http POST "/hubs/import-progress/negotiate?negotiateVersion=1" "" 200 -H "$(auth)" -H "Content-Length: 0"
CONN_TOKEN=$(jq -r '.connectionToken // empty' <<<"$CV_HTTP_BODY")
[ -n "$CONN_TOKEN" ] || cv_fail "expected connectionToken from SignalR negotiate got $CV_HTTP_BODY" $LINENO
CONN_TOKEN_ENC=$(printf '%s' "$CONN_TOKEN" | jq -sRr @uri)

cv_prereq "open SignalR Server-Sent Events stream for real-time updates" $LINENO
: > "$SSE_FILE"
: > "$SSE_ERR"
command curl -sS -N --max-time 60 \
  -H "Accept: text/event-stream" \
  -H "$(auth)" \
  "${BASE_URL}/hubs/import-progress?id=${CONN_TOKEN_ENC}" \
  > "$SSE_FILE" 2> "$SSE_ERR" &
SSE_PID=$!

SSE_OPEN=0
for _ in $(seq 1 100); do
  if [ -s "$SSE_FILE" ]; then
    SSE_OPEN=1
    break
  fi
  if ! kill -0 "$SSE_PID" 2>/dev/null; then
    break
  fi
  sleep 0.05
done
[ "$SSE_OPEN" = "1" ] || cv_fail "SignalR SSE stream did not open (err: $(cat "$SSE_ERR" 2>/dev/null || true))" $LINENO

cv_prereq "complete SignalR JSON hub handshake" $LINENO
HANDSHAKE_PAYLOAD="{\"protocol\":\"json\",\"version\":1}${RS}"
cv_http POST "/hubs/import-progress?id=${CONN_TOKEN_ENC}" "$HANDSHAKE_PAYLOAD" 200 -H "$(auth)"

HANDSHAKE_OK=0
for _ in $(seq 1 100); do
  if sse_frames_json | jq -e 'any(.[]; type == "object" and (has("type") | not) and ((.error // "") == ""))' >/dev/null 2>&1; then
    HANDSHAKE_OK=1
    break
  fi
  sleep 0.05
done
[ "$HANDSHAKE_OK" = "1" ] || cv_fail "SignalR handshake ack not received on SSE stream: $(cat "$SSE_FILE" 2>/dev/null || true)" $LINENO

cv_prereq "subscribe SignalR connection to import job $JOB_ID" $LINENO
SUB_PAYLOAD="{\"type\":1,\"invocationId\":\"1\",\"target\":\"SubscribeToImportJob\",\"arguments\":[${JOB_ID}]}${RS}"
cv_http POST "/hubs/import-progress?id=${CONN_TOKEN_ENC}" "$SUB_PAYLOAD" 200 -H "$(auth)"

SUB_OK=0
for _ in $(seq 1 100); do
  if sse_frames_json | jq -e 'any(.[]; .type == 3 and .invocationId == "1" and (.error == null))' >/dev/null 2>&1; then
    SUB_OK=1
    break
  fi
  sleep 0.05
done
[ "$SUB_OK" = "1" ] || cv_fail "SignalR SubscribeToImportJob did not succeed: $(cat "$SSE_FILE" 2>/dev/null || true)" $LINENO

# When
cv_step When "the rider starts the import" $LINENO
cv_http POST /api/imports/start "{\"importJobId\":$JOB_ID,\"overrideAllDuplicates\":false,\"resolutions\":[]}" 202 -H "$(auth)"
START_BODY="$CV_HTTP_BODY"

# Then
cv_step Then "progress starts at 0% and real-time updates arrive for 25%, 50%, 75%, and 100% in order" $LINENO
START_STATUS=$(jq -r '.status // empty' <<<"$START_BODY")
[ "$START_STATUS" = "processing" ] || cv_fail "expected start status processing got $START_STATUS ($START_BODY)" $LINENO

# Read initial status right after start to confirm progress begins at 0%
cv_http GET "/api/imports/$JOB_ID/status" 200 -H "$(auth)"
INITIAL_PERCENT=$(jq -r '.percentComplete' <<<"$CV_HTTP_BODY")
INITIAL_PROCESSED=$(jq -r '.processedRows' <<<"$CV_HTTP_BODY")
[ "$INITIAL_PERCENT" = "0" ] || cv_fail "expected initial percentComplete 0 got $INITIAL_PERCENT ($CV_HTTP_BODY)" $LINENO
[ "$INITIAL_PROCESSED" = "0" ] || cv_fail "expected initial processedRows 0 got $INITIAL_PROCESSED ($CV_HTTP_BODY)" $LINENO

# Wait for real-time SignalR push notifications until completion (no status polling)
COMPLETED_PUSHED=0
for _ in $(seq 1 250); do
  if sse_frames_json | jq -e --argjson jid "$JOB_ID" 'any(.[]; .type == 1 and .target == "import.progress" and (.arguments[0].importJobId == $jid) and (.arguments[0].status == "completed"))' >/dev/null 2>&1; then
    COMPLETED_PUSHED=1
    break
  fi
  if ! kill -0 "$SSE_PID" 2>/dev/null; then
    break
  fi
  sleep 0.1
done

SSE_FRAMES=$(sse_frames_json)
cleanup_sse

[ "$COMPLETED_PUSHED" = "1" ] || cv_fail "expected real-time completed progress notification over SignalR got frames: $SSE_FRAMES" $LINENO

PROGRESS_EVENTS=$(jq --argjson jid "$JOB_ID" \
  '[.[] | select(.type == 1 and .target == "import.progress") | .arguments[0] | select(.importJobId == $jid)]' \
  <<<"$SSE_FRAMES")

EVENT_COUNT=$(jq 'length' <<<"$PROGRESS_EVENTS")
[ "$EVENT_COUNT" -ge 4 ] || cv_fail "expected at least 4 pushed milestone events got $EVENT_COUNT ($PROGRESS_EVENTS)" $LINENO

# Verify every pushed event is scoped to this rider and total row count
WRONG_SCOPE=$(jq --argjson rid "$RIDER_ID" --argjson total "$ROW_COUNT" \
  '[.[] | select(.riderId != $rid or .totalRows != $total)] | length' \
  <<<"$PROGRESS_EVENTS")
[ "$WRONG_SCOPE" = "0" ] || cv_fail "unexpected riderId or totalRows in pushed events: $PROGRESS_EVENTS" $LINENO

# Collapse consecutive duplicate percentages (100% milestone + final completed notification at 100%)
MILESTONE_SEQUENCE=$(jq -c \
  'reduce .[].percentComplete as $p ([]; if length == 0 or .[-1] != $p then . + [$p] else . end)' \
  <<<"$PROGRESS_EVENTS")
[ "$MILESTONE_SEQUENCE" = "[25,50,75,100]" ] || cv_fail "expected real-time milestone sequence [25,50,75,100] got $MILESTONE_SEQUENCE (events: $PROGRESS_EVENTS)" $LINENO

# Verify final pushed event reports completion with all rows imported
LAST_EVENT=$(jq '.[-1]' <<<"$PROGRESS_EVENTS")
LAST_STATUS=$(jq -r '.status' <<<"$LAST_EVENT")
LAST_PERCENT=$(jq -r '.percentComplete' <<<"$LAST_EVENT")
LAST_IMPORTED=$(jq -r '.importedRows' <<<"$LAST_EVENT")
[ "$LAST_STATUS" = "completed" ] || cv_fail "expected final pushed status completed got $LAST_STATUS ($LAST_EVENT)" $LINENO
[ "$LAST_PERCENT" = "100" ] || cv_fail "expected final pushed percentComplete 100 got $LAST_PERCENT ($LAST_EVENT)" $LINENO
[ "$LAST_IMPORTED" = "$ROW_COUNT" ] || cv_fail "expected final pushed importedRows $ROW_COUNT got $LAST_IMPORTED ($LAST_EVENT)" $LINENO

# Verify persisted status agrees with completed state
cv_http GET "/api/imports/$JOB_ID/status" 200 -H "$(auth)"
FINAL_STATUS=$(jq -r '.status' <<<"$CV_HTTP_BODY")
FINAL_PERCENT=$(jq -r '.percentComplete' <<<"$CV_HTTP_BODY")
FINAL_IMPORTED=$(jq -r '.importedRows' <<<"$CV_HTTP_BODY")
[ "$FINAL_STATUS" = "completed" ] || cv_fail "expected final persisted status completed got $FINAL_STATUS ($CV_HTTP_BODY)" $LINENO
[ "$FINAL_PERCENT" = "100" ] || cv_fail "expected final persisted percentComplete 100 got $FINAL_PERCENT ($CV_HTTP_BODY)" $LINENO
[ "$FINAL_IMPORTED" = "$ROW_COUNT" ] || cv_fail "expected final persisted importedRows $ROW_COUNT got $FINAL_IMPORTED ($CV_HTTP_BODY)" $LINENO

# Cleanup
cv_step Cleanup "delete imported rides" $LINENO
cv_http GET "/api/rides/history?page=1&pageSize=100" -H "$(auth)"
if [ "$CV_HTTP_STATUS" = "200" ]; then
  for rid in $(jq -r '.rides[].rideId' <<<"$CV_HTTP_BODY"); do
    cv_http DELETE "/api/rides/$rid" -H "$(auth)" || true
  done
fi

echo "CODEVALID_TEST_ASSERTION_OK:api_85162628_3"
