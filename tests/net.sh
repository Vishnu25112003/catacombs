#!/usr/bin/env bash
# Usage: tests/net.sh <log dir>. Host, two guests (one on a bad connection), a quitter and a latecomer who joins mid-match.
cd "$(dirname "$0")/.." || exit 1
out=${1:?log dir}; mkdir -p "$out"; rm -f "$out"/net-*.log
python3 -I tests/lag_proxy.py 27440 27431 50 & px=$!
run() { timeout 55 godot --headless res://tests/net.tscn -- "${@:2}" >"$out/net-$1.log" 2>&1; }
pids=()
run host host & pids+=($!); sleep 1
run near guest 27431 & pids+=($!)
run laggy guest 27440 & pids+=($!)
run quitter quitter 27431 & pids+=($!)
run late late & pids+=($!)
bad=0; for p in "${pids[@]}"; do wait "$p" || bad=1; done; kill $px 2>/dev/null
grep -hE '^(ok|FAIL)|mean_correction|done,' "$out"/net-*.log
grep -hE 'SCRIPT ERROR|^ERROR' -A2 "$out"/net-*.log | sort | uniq -c | sort -rn | head -12
grep -q 'SCRIPT ERROR' "$out"/net-*.log && bad=1
[ "$(grep -h '^RESULT' "$out"/net-{host,near,laggy,late}.log | sort -u | wc -l)" = 1 ] && echo "ok   all devices agree on the score" || { echo "FAIL scores differ"; grep RESULT "$out"/net-*.log; bad=1; }
echo "net=$bad"; exit $bad
