#!/bin/sh
# The automatic player, three ways to play side by side:  tools/pace.sh [minutes] [starting cash] [v for every step]
cd "$(dirname "$0")/.." || exit 1
tools/godot.sh --headless --import >/tmp/godot-import.log 2>&1
for way in yes first pick; do tools/godot.sh --headless -s tests/pace.gd -- $way "${1:-30}" "${2:-6000}" $3 >/tmp/pace-$way.txt 2>&1 & done
wait
for way in yes first pick; do grep -v '^Godot Engine\|^$' /tmp/pace-$way.txt; done
