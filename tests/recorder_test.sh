#!/usr/bin/env bash
# Tests carcan-record on a virtual CAN bus (no hardware, no systemd needed).
#   1) two bursts separated by silence -> two files with exact frame counts
#   2) stop (SIGTERM) in the middle of a burst -> file closed cleanly
#   3) simulated power cut (SIGKILL) -> leftover kept as *_partial on next start
# Usage: sudo tests/recorder_test.sh [path/to/carcan-record]

set -u
REC=${1:-/opt/carcan/bin/carcan-record}
IF=vcan_rt
TMP=$(mktemp -d /tmp/carcan-rt.XXXX)
export CARCAN_DATA_DIR=$TMP/data CARCAN_RUN_DIR=$TMP/run
export CARCAN_IDLE_TIMEOUT_MS=1500 CARCAN_MIN_FREE_MB=1
TRIPS=$CARCAN_DATA_DIR/trips
mkdir -p "$CARCAN_RUN_DIR"; echo 42 > "$CARCAN_RUN_DIR/session"

modprobe vcan
ip link show "$IF" >/dev/null 2>&1 || ip link add "$IF" type vcan

fail=0
ok()   { printf '%-52s OK %s\n' "$1" "${2:-}"; }
bad()  { printf '%-52s FAIL %s\n' "$1" "${2:-}"; fail=1; }
frames() { zstdcat -q "$1" 2>/dev/null | wc -l; }
file_with_id() { for f in "$TRIPS"/*.log.zst; do zstdcat -q "$f" 2>/dev/null | grep -q " $IF $1#" && echo "$f"; done | head -n1; }

"$REC" "$IF" > "$TMP/rec1.log" 2>&1 & rpid=$!
sleep 1

cangen "$IF" -g 1 -n 1000 -I 123 -L 8; sleep 3
cangen "$IF" -g 1 -n 500  -I 456 -L 8; sleep 3
cangen "$IF" -g 1 -n 5000 -I 789 -L 8 & gpid=$!
sleep 1.5
kill -TERM "$rpid"; wait "$rpid"; rc=$?
kill "$gpid" 2>/dev/null; wait "$gpid" 2>/dev/null

[[ $rc -eq 0 ]] && ok "recorder stops cleanly on SIGTERM" || bad "recorder stops cleanly on SIGTERM" "exit $rc"
f=$(file_with_id 123); n=$([[ -n $f ]] && frames "$f" || echo 0)
[[ $n -eq 1000 ]] && ok "segment 1: all frames recorded" "($n/1000)" || bad "segment 1: all frames recorded" "($n/1000)"
f=$(file_with_id 456); n=$([[ -n $f ]] && frames "$f" || echo 0)
[[ $n -eq 500 ]] && ok "segment 2: all frames recorded" "($n/500)" || bad "segment 2: all frames recorded" "($n/500)"
f=$(file_with_id 789); n=$([[ -n $f ]] && frames "$f" || echo 0)
[[ $n -gt 0 ]] && zstd -tq "$f" && ok "segment 3: closed cleanly when stopped" "($n frames)" || bad "segment 3: closed cleanly when stopped" "($n frames)"
c=$(ls "$TRIPS"/s00042_*Z_"$IF".log.zst 2>/dev/null | wc -l)
[[ $c -eq 3 ]] && ok "3 files named s00042_<UTC time>_$IF.log.zst" || bad "3 files named s00042_<UTC time>_$IF.log.zst" "($c)"

# power cut: kill everything hard in the middle of a large burst
"$REC" "$IF" > "$TMP/rec2.log" 2>&1 & rpid=$!
sleep 1
cangen "$IF" -g 0 -i -n 20000 -I 7AB -L 8; sleep 0.5
desc() { local c; for c in $(pgrep -P "$1"); do echo "$c"; desc "$c"; done; }
kill -KILL "$rpid" $(desc "$rpid") 2>/dev/null; wait "$rpid" 2>/dev/null
"$REC" "$IF" > "$TMP/rec3.log" 2>&1 & rpid=$!
sleep 1; kill -TERM "$rpid"; wait "$rpid"
p=$(ls "$TRIPS"/*_partial.log.zst 2>/dev/null | head -n1)
n=$([[ -n $p ]] && frames "$p" || echo 0)
[[ $n -gt 0 ]] && zstd -tq "$p" && ok "power cut: readable part kept as *_partial" "($n frames)" || bad "power cut: readable part kept as *_partial" "($n frames)"
[[ -z $(ls "$TRIPS"/*.part* 2>/dev/null) ]] && ok "no temporary files left" || bad "no temporary files left"

ip link del "$IF"
if [[ $fail -eq 0 ]]; then
  echo "RESULT: ALL OK"; rm -rf "$TMP"
else
  echo "RESULT: SOMETHING FAILED (logs in $TMP)"; ls -l "$TRIPS"; cat "$TMP"/rec*.log
fi
exit $fail
