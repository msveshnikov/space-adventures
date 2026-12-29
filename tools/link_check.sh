#!/usr/bin/env bash
# Signing in with a code, end to end: a local relay and real game clients. Every "fails=" line must be 0 (about 40 s).
#   bash tools/link_check.sh                                        the project
#   GODOT=build/windows/SpaceAdventures.exe bash tools/link_check.sh    an exported build
# The clients get their own empty user folder, so the player's settings and saves here do not matter and stay as they are.
cd "$(dirname "$0")/.."
P=(--path .)
[ -n "$GODOT" ] && P=()
G="${GODOT:-/c/My-progs/Godot/Godot_v4.7.2-stable_win64.exe}"
T="$(mktemp -d)"
PORT=8096 DATA_DIR="$T/data" node server/relay.js > "$T/relay.log" 2>&1 & RELAY=$!
trap 'kill $RELAY $A 2>/dev/null' EXIT
sleep 1
export APPDATA="$(cygpath -w "$T" 2>/dev/null || echo "$T")"
run() { timeout 60 "$G" --headless "${P[@]}" -- --server=ws://127.0.0.1:8096 "$@"; }
run --fresh --pilot=TestA --mptest=LA > "$T/a.log" 2>&1 & A=$!
for i in $(seq 25); do grep -q 'MPLINK CODE' "$T/a.log" && break; sleep 1; done
CODE="$(grep -a -o 'MPLINK CODE [0-9]*' "$T/a.log" | grep -o '[0-9]*$')"
if [ -z "$CODE" ]; then echo "no code, fails=1"; cat "$T/a.log"; exit 1; fi
run --fresh --pilot=TestB --mptest=LB "--code=$CODE" > "$T/b.log" 2>&1
run --pilot=TestB --mptest=LC > "$T/c.log" 2>&1
wait $A
grep -a -h 'MPLINK\|SCRIPT ERROR\|Parse Error' "$T/a.log" "$T/b.log" "$T/c.log"
grep -v Warning "$T/relay.log"
echo "logs: $T"
