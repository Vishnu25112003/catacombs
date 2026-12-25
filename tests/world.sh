#!/usr/bin/env bash
# Usage: tests/world.sh <log dir>. Public rooms and the playground, with strangers coming and going.
# RELAY=wss://... uses a relay that is already online; anyone really playing there would disturb it.
cd "$(dirname "$0")/.." || exit 1
out=${1:?log dir}; mkdir -p "$out"; out=$(realpath "$out"); rm -f "$out"/world-*.log
where=${RELAY:-ws://127.0.0.1:8793}
if [ -z "$RELAY" ]; then
  (cd relay && exec timeout 90 ${WRANGLER:-npx --yes wrangler@4.177.0} dev --port 8793 --inspector-port 9243 --ip 127.0.0.1 --persist-to "$out/relay-world" </dev/null) >"$out/world-relay.log" 2>&1 & relay=$!
  for _ in $(seq 60); do curl -s -m 2 http://127.0.0.1:8793 >/dev/null && break; sleep .5; done
fi
run() { timeout 75 godot --headless res://tests/world.tscn -- "$2" "$where" $3 >"$out/world-$1.log" 2>&1; }
pids=()
run host host & pids+=($!)
run random random & pids+=($!)
run first first & pids+=($!)
for i in 1 2 3 4; do run drop$i drop $i & pids+=($!); done
bad=0; for p in "${pids[@]}"; do wait "$p" || bad=1; done; [ -n "$relay" ] && kill $relay 2>/dev/null
logs=("$out"/world-{host,random,first,drop1,drop2,drop3,drop4}.log)
grep -hE '^(ok|FAIL)' "${logs[@]}"
grep -hE 'SCRIPT ERROR|^ERROR' -A2 "${logs[@]}" | sort | uniq -c | sort -rn | head -12
grep -q 'SCRIPT ERROR' "${logs[@]}" && bad=1
for what in SEATS MOVED; do
  [ "$(grep -h "^$what" "${logs[@]}" | sort -u | wc -l)" = 1 ] && echo "ok   world: same for all: $what" || { echo "FAIL world: $what differ"; grep -h "^$what" "${logs[@]}"; bad=1; }
done
echo "world=$bad"; exit $bad
