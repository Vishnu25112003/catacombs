#!/usr/bin/env bash
# Usage: tests/run.sh <screenshot dir>. Checks scripts load, then runs all the tests at once.
cd "$(dirname "$0")/.." || exit 1
out=${1:?screenshot dir}; mkdir -p "$out"
export XDG_DATA_HOME=$(realpath "$out")/data  # so tests never touch the player's own settings
mkdir -p "$XDG_DATA_HOME"
timeout 60 godot --headless --import >"$out/import.log" 2>&1
for f in $(find scripts tests -name '*.gd'); do echo "$f"; done | \
  xargs -P 4 -I{} sh -c 'timeout 30 godot --headless --check-only --script "res://{}" 2>&1 | grep -E "Parse Error" | grep -vE "Identifier \"?(Sfx|Config|Net)|Identifier not found: (Sfx|Config|Net)" | sed "s|^|{}: |"' | sort -u >"$out/parse.log"
if [ -s "$out/parse.log" ]; then cat "$out/parse.log"; exit 1; fi
"$PWD/tests/world.sh" "$out" >"$out/world.txt" 2>&1 & w=$!
"$PWD/tests/net.sh" "$out" >"$out/net.txt" 2>&1 & d=$!
"$PWD/tests/online.sh" "$out" >"$out/online.txt" 2>&1 & g=$!
"$PWD/tests/back.sh" "$out" >"$out/back.txt" 2>&1 & k=$!
timeout 75 godot --headless res://tests/soak.tscn >"$out/soak.log" 2>&1 & a=$!
timeout 75 godot --headless res://tests/soak.tscn -- gravity=0 boost=0 weapon=taper drops=0 >"$out/soak-light.log" 2>&1 & h=$!
timeout 75 godot --headless res://tests/soak.tscn -- gravity=200 boost=25 special=damage >"$out/soak-heavy.log" 2>&1 & i=$!
timeout 60 godot --headless res://tests/rules.tscn >"$out/rules.log" 2>&1 & j=$!
timeout 90 xvfb-run -a -s "-screen 0 1600x800x24" godot --rendering-driver opengl3 --resolution 1280x720 res://tests/shots.tscn -- "$out" >"$out/shots.log" 2>&1 & b=$!
timeout 30 godot --headless res://tests/loading.tscn >"$out/loading.log" 2>&1 & q=$!
timeout 40 godot --headless res://tests/layout.tscn >"$out/layout.log" 2>&1 & e=$!
timeout 40 godot --headless res://tests/touch.tscn >"$out/touch.log" "$out/layout.log" 2>&1 & c=$!
wait $a; ra=$?; wait $b; rb=$?; wait $c; rc=$?; wait $d; rd=$?; wait $e; re=$?; wait $g; rg=$?; wait $h; rh=$?; wait $i; ri=$?; wait $j; rj=$?; wait $w; rw=$?; wait $q; rq=$?; wait $k; rk=$?
# 64 players each: only fair on a computer that isn't busy with the tests above
"$PWD/tests/crowd.sh" "$out" lan >"$out/crowd-lan.txt" 2>&1 & l=$!
"$PWD/tests/crowd.sh" "$out" online >"$out/crowd-online.txt" 2>&1 & o=$!
wait $l; rl=$?; wait $o; ro=$?; cat "$out/crowd-lan.txt" "$out/crowd-online.txt"
 cat "$out/layout.log" | grep -E "^(ok|FAIL)"; cat "$out/net.txt" "$out/online.txt" "$out/world.txt" "$out/back.txt"
grep -hE 'SCRIPT ERROR' -A1 "$out"/soak*.log "$out/shots.log" "$out/touch.log" "$out/rules.log" "$out/layout.log" "$out/loading.log" | sort | uniq -c | head -20
grep -E 'kills=|total=|ESCAPED|NO ROUTE|STONE|TIMED' "$out"/soak*.log
grep -E "^(ok|FAIL)" "$out/touch.log"
grep -hE "^(ok|FAIL)" "$out/rules.log" "$out/loading.log"
echo "soak=$ra light=$rh heavy=$ri rules=$rj shots=$rb touch=$rc layout=$re loading=$rq"
[ $rq -eq 0 ] && [ $rk -eq 0 ] && [ $rw -eq 0 ] && [ $ra -eq 0 ] && [ $rb -eq 0 ] && [ $rc -eq 0 ] && [ $rd -eq 0 ] && [ $re -eq 0 ] && [ $rg -eq 0 ] && [ $rh -eq 0 ] && [ $ri -eq 0 ] && [ $rj -eq 0 ] && [ $rl -eq 0 ] && [ $ro -eq 0 ] && ! grep -q 'SCRIPT ERROR' "$out"/soak*.log "$out/shots.log" "$out/touch.log" "$out/rules.log" "$out/layout.log"
