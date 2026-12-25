#!/usr/bin/env bash
# Usage: tests/crowd.sh <log dir> lan|online. A full room of 64. RELAY=wss://... uses a relay that is already online.
cd "$(dirname "$0")/.." || exit 1
out=${1:?log dir}; mkdir -p "$out"; out=$(realpath "$out"); k=${2:?lan or online}; rm -f "$out/crowd-$k"-*; code="$out/crowd-$k-code"; where=lan; real=(27431)
if [ "$k" = online ]; then
  where=${RELAY:-ws://127.0.0.1:8790}
  if [ -z "$RELAY" ]; then
    (cd relay && exec timeout 100 ${WRANGLER:-npx --yes wrangler@4.177.0} dev --port 8790 --inspector-port 9239 --ip 127.0.0.1 --persist-to "$out/relay-crowd" </dev/null) >"$out/crowd-$k-relay.log" 2>&1 & relay=$!
    for _ in $(seq 60); do curl -s -m 2 http://127.0.0.1:8790 >/dev/null && break; sleep .5; done
  fi
  real=("$where" "$code")
fi
run() { timeout 85 godot --headless "res://tests/$2.tscn" -- "${@:3}" >"$out/crowd-$k-$1.log" 2>&1; }
run host crowd host $where "$code" & a=$!; [ $k = lan ] && sleep 1
run guests crowd guests $where "$code" & b=$!
run real net guest "${real[@]}" & c=$!
bad=0; for p in $a $b $c; do wait $p || bad=1; done; [ -n "$relay" ] && kill $relay 2>/dev/null
grep -hE '^(ok|FAIL)|mean_corr|physics:|per guest' "$out/crowd-$k"-{host,guests,real}.log
grep -hE 'SCRIPT ERROR|^ERROR' -A2 "$out/crowd-$k"-*.log | sort | uniq -c | sort -rn | head -12
grep -q 'SCRIPT ERROR' "$out/crowd-$k"-*.log && bad=1
[ "$(grep -h '^RESULT' "$out/crowd-$k"-{host,real}.log | sort -u | wc -l)" = 1 ] || { echo "FAIL scores differ"; bad=1; }
echo "crowd-$k=$bad"; exit $bad
