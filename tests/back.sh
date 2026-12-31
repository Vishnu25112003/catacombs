#!/usr/bin/env bash
# Usage: tests/back.sh <log dir>. A guest whose game is stopped for 12 seconds, then until the host gives up, and which then crashes.
# In a network of its own, so it can run beside tests/net.sh, which uses the same port.
cd "$(dirname "$0")/.." || exit 1
[ -n "$ALONE" ] || exec env ALONE=1 unshare -rn "$0" "$@"
ip link set lo up
out=${1:?log dir}; mkdir -p "$out"; rm -f "$out"/back-*.log
timeout 130 godot --headless res://tests/back.tscn -- host >"$out/back-host.log" 2>&1 & h=$!
godot --headless res://tests/back.tscn -- guest >"$out/back-guest.log" 2>&1 & g=$!
bad=0
until_said() { for _ in $(seq 600); do grep -q "$1" "$out/back-${2:-guest}.log" && return; sleep 0.1; done; }
until_said READY; kill -STOP $g; sleep 12; kill -CONT $g
until_said AGAIN; kill -STOP $g; until_said "a long silence" host; kill -CONT $g
until_said CRASH; grep -q '^FAIL' "$out/back-guest.log" && bad=1; kill -KILL $g
timeout 40 godot --headless res://tests/back.tscn -- again >"$out/back-again.log" 2>&1 & n=$!
wait $h || bad=1; wait $n || bad=1
grep -hE '^(ok|FAIL)|done,' "$out"/back-*.log
grep -q 'SCRIPT ERROR' "$out"/back-*.log && { grep -h 'SCRIPT ERROR' -A2 "$out"/back-*.log | head; bad=1; }
echo "back=$bad"; exit $bad
