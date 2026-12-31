#!/bin/sh
# Tests of the rules, without a window:  tools/test.sh  or  tools/test.sh gear
cd "$(dirname "$0")/.." || exit 1
tools/godot.sh --headless --import >/tmp/godot-import.log 2>&1 || { cat /tmp/godot-import.log; exit 1; }
out=$(tools/godot.sh --headless -s tests/run.gd -- "$@" 2>&1); code=$?
echo "$out" | grep -v '^Godot Engine\|^$'
echo "$out" | grep -q 'SCRIPT ERROR' && exit 1
exit $code
