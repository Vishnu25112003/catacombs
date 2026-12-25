#!/usr/bin/env bash
# Usage: tests/online.sh <log dir>. The match of net.sh, played through the online relay running on this computer.
# RELAY=wss://... plays it through a relay that is already online instead.
cd "$(dirname "$0")/.." || exit 1
out=${1:?log dir}; mkdir -p "$out"; out=$(realpath "$out"); rm -f "$out"/online-*.log "$out/code"
relay=${RELAY:-ws://127.0.0.1:8787}; slow=$relay; jobs=()
if [ -z "$RELAY" ]; then
  (cd relay && exec timeout 90 ${WRANGLER:-npx --yes wrangler@4.177.0} dev --port 8787 --ip 127.0.0.1 --persist-to "$out/relay" </dev/null) >"$out/relay.log" 2>&1 & jobs+=($!)
  python3 -I tests/lag_tcp.py 8788 8787 80 mobile & jobs+=($!); slow=ws://127.0.0.1:8788
  for _ in $(seq 60); do curl -s -m 2 http://127.0.0.1:8787 >/dev/null && break; sleep .5; done
fi
run() { timeout 80 godot --headless res://tests/net.tscn -- "${@:2}" "$out/code" >"$out/online-$1.log" 2>&1; }
pids=()
run host host $slow & pids+=($!)
run near guest $relay & pids+=($!)
run laggy guest $slow & pids+=($!)
run quitter quitter $relay & pids+=($!)
run late late $relay & pids+=($!)
run wrong wrong $relay & pids+=($!)
bad=0; for p in "${pids[@]}"; do wait "$p" || bad=1; done; [ ${#jobs[@]} -gt 0 ] && kill "${jobs[@]}" 2>/dev/null
grep -hE '^(ok|FAIL)|mean_correction|done,' "$out"/online-*.log
grep -hE 'SCRIPT ERROR|^ERROR' -A2 "$out"/online-*.log | sort | uniq -c | sort -rn | head -12
grep -q 'SCRIPT ERROR' "$out"/online-*.log && bad=1
[ "$(grep -h '^RESULT' "$out"/online-{host,near,laggy,late}.log | sort -u | wc -l)" = 1 ] && echo "ok   all devices agree on the score" || { echo "FAIL scores differ"; bad=1; }
echo "online=$bad"; exit $bad
